import assert from "node:assert/strict";
import test from "node:test";
import { createHash,createHmac,randomBytes,randomUUID } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { join } from "node:path";
import { mkdtemp,mkdir,readdir,readFile,unlink,rmdir } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import pg from "pg";
import argon2 from "argon2";
import { completeReset, verificationSubjects } from "../src/modules/auth/verification.ts";
import { loginSubject } from "../src/modules/auth/login.ts";

function target(variable,role){
  const u=new URL(process.env[variable]);
  assert.ok(u.protocol==="postgresql:"&&u.hostname==="localhost"&&u.port==="5432"&&u.username===role&&u.pathname==="/arthamuda_dev"&&!u.search&&!u.hash);
  return u.href;
}
test("remaining private API and password reset on local PostgreSQL",async t=>{
  const admin=new pg.Client({connectionString:target("MIGRATION_URL","postgres")});
  const runtime=target("DATABASE_URL","arthamuda_dev_user");
  const ids=[randomUUID(),randomUUID()],emails=ids.map(x=>x+"@example.invalid");
  const foreign=randomUUID()+"@example.invalid";
  const category=randomUUID(),child=randomUUID(),archived=randomUUID();
  const key=randomBytes(32),cursorKey=randomBytes(32),password=randomBytes(20).toString("hex");
  const directory=await mkdtemp(join(process.env.LOCALAPPDATA,"ArthaMuda","qa-api-"));
  const mailbox=join(directory,"ArthaMuda","verification-mail");await mkdir(mailbox,{recursive:true});
  const cfg={limiterKey:key,source:"127.0.0.1"};
  let server,stopped,token="",other="",firstId="",oldId="";
  const base="http://127.0.0.1:49335/api/v1";
  async function api(path,status,{method="GET",body,auth=token,headers={}}={}){
    const r=await fetch(base+path,{method,headers:{"content-type":"application/json",
      ...(auth?{authorization:"Bearer "+auth}:{}),...headers},body:body===undefined?undefined:JSON.stringify(body)});
    const json=r.status===204?{}:await r.json();
    assert.equal(r.status,status,path+" "+method+" "+(json.error?.code??""));
    assert.ok(r.headers.get("x-request-id"));
    if(json.meta)assert.equal(json.meta.request_id,r.headers.get("x-request-id"));
    return {...json,headers:r.headers};
  }
  const post=(body,headers={})=>({method:"POST",body,headers});
  const idem=(k=randomUUID())=>({"Idempotency-Key":k});
  const patch=(etag,body,k=randomUUID())=>({method:"PATCH",body,headers:{...idem(k),"If-Match":etag}});
  async function login(index,pw=password){
    return (await api("/auth/login",200,{...post({email:emails[index],password:pw}),auth:""})).data.session_token;
  }
  await admin.connect();
  try {
    const hash=await argon2.hash(password,{type:argon2.argon2id,memoryCost:19456,timeCost:2,parallelism:1});
    for(const [i,id] of ids.entries())await admin.query("INSERT INTO users(id,email,password_hash,timezone,email_verified_at) VALUES($1,$2,$3,'Asia/Jakarta',now())",[id,emails[i],hash]);
    for(const [id,parent] of [[category,null],[child,category],[archived,null]])await admin.query(
      "INSERT INTO categories(id,parent_id,name,name_key,icon_key,color_key) VALUES($1,$2,$3,$3,'test','test')",[id,parent,id]);
    const env={...process.env,DATABASE_URL:runtime,LOCALAPPDATA:directory,LOGIN_LIMITER_KEY:key.toString("hex"),
      HISTORY_CURSOR_KEY:cursorKey.toString("hex"),NEXT_TELEMETRY_DISABLED:"1"};
    for(const k of ["MIGRATION_URL","PGPASSWORD","PGUSER"])delete env[k];
    server=spawn(process.execPath,["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p","49335"],
      {env,windowsHide:true,stdio:["ignore","pipe","pipe"]});
    stopped=once(server,"exit");let ready=false;
    server.stdout.on("data",b=>{if(/Ready in/i.test(b.toString()))ready=true;});server.stderr.resume();
    for(let i=0;i<150&&!ready&&server.exitCode===null;i++)await delay(100);
    assert.ok(ready);token=await login(0);other=await login(1);
    const dates=(await admin.query(`SELECT to_char(now() at time zone 'Asia/Jakarta','YYYY-MM-DD') today,
      to_char(date_trunc('month',now() at time zone 'Asia/Jakarta')-interval '3 months','YYYY-MM-DD') old`)).rows[0];
    const create=async(amount,date=dates.today,root=category,sub=null,auth=token)=>{
      const r=await api("/transactions",201,{...post({type:"expense",category_id:root,subcategory_id:sub,transaction_date:date,
        transaction_time:"12:00:00",amount_idr:String(amount)},idem()),auth});return r.data.id;
    };
    await t.test("035 history, cursors, frozen period and ownership",async()=>{
      assert.deepEqual((await api("/transactions",200)).data,[]);
      firstId=await create(10,dates.today,category,child);await create(20);await create(30);
      await create(90,dates.today,category,null,other);
      oldId=await create(40,dates.old);
      const first=await api("/transactions?limit=2",200);
      const cursor=first.meta.pagination.next_cursor;assert.ok(cursor);
      const page=await api("/transactions?limit=2&cursor="+cursor,200);
      assert.equal(page.meta.pagination.has_more,false);
      assert.equal(new Set([...first.data,...page.data].map(x=>x.id)).size,3);
      for(const q of ["type=income","range=12w","limit=1"])await api("/transactions?cursor="+cursor+"&"+q,400);
      await api("/transactions?limit=2&cursor="+cursor,400,{auth:other});
      await api("/transactions?limit=2&cursor="+cursor+"x",400);
      const payload=JSON.parse(Buffer.from(cursor.split(".")[0],"base64url"));
      function sign(x){const b=Buffer.from(JSON.stringify(x)).toString("base64url");return b+"."+createHmac("sha256",cursorKey).update(b).digest("base64url");}
      const expired=await api("/transactions?limit=2&cursor="+sign({...payload,exp:Date.now()-1}),400);
      assert.equal(expired.error.code,"CURSOR_EXPIRED");
      const frozen=await api("/transactions?limit=2&cursor="+sign({...payload,from:dates.old,to:dates.old}),200);
      assert.equal(frozen.meta.period.to,dates.old);assert.deepEqual(frozen.data.map(x=>x.id),[oldId]);
      for(const range of ["7d","30d","12w","6m"])await api("/transactions?range="+range,200);
      await api("/transactions?limit=101",422);
      await admin.query(`INSERT INTO transactions(id,user_id,category_id,type,amount_idr,transaction_date,transaction_time)
        SELECT gen_random_uuid(),$1,$2,'expense',1,$3::date,'12:00:00' FROM generate_series(1,101)`,[ids[1],category,dates.today]);
      assert.equal((await api("/transactions",200,{auth:other})).data.length,20);
      assert.equal((await api("/transactions?limit=100",200,{auth:other})).data.length,100);
    });
    await t.test("036 balance, concurrent targets, replay and unchanged adjustment",async()=>{
      const b=(await api("/balance",200)).data;assert.deepEqual(b,{balance_idr:"-100",balance_version:"4"});
      const path="/balance/adjustments",body={target_balance_idr:"0",expected_version:"4"},k=randomUUID();
      const race=await Promise.all([1,2].map(()=>fetch(base+path,{method:"POST",headers:{"content-type":"application/json",authorization:"Bearer "+token,...idem(k)},body:JSON.stringify(body)})));
      assert.deepEqual(race.map(r=>r.status).sort(),[200,201]);
      const replay=await api(path,200,post(body,idem(k)));assert.equal(replay.data.changed,true);
      const conflict=await api(path,409,post(body,idem()));assert.equal(conflict.error.details.current_version,"5");
      const noopKey=randomUUID(),noop={...body,expected_version:"5"};
      assert.equal((await api(path,200,post(noop,idem(noopKey)))).data.adjustment_id,null);
      assert.equal((await api(path,200,post(noop,idem(noopKey)))).data.replayed,true);
      await api(path,409,post({...noop,target_balance_idr:"1"},idem(noopKey)));
      assert.equal((await admin.query("SELECT id FROM balance_adjustments WHERE user_id=$1",[ids[0]])).rowCount,1);
      // Force an error after the adjustment insert and verify the database rolled it back.
      await admin.query("UPDATE users SET balance_version=9223372036854775807 WHERE id=$1",[ids[0]]);
      const rollbackKey=randomUUID();
      await api(path,500,post({target_balance_idr:"99",expected_version:"9223372036854775807"},idem(rollbackKey)));
      assert.equal((await admin.query("SELECT id FROM balance_adjustments WHERE user_id=$1",[ids[0]])).rowCount,1);
      assert.equal((await admin.query("SELECT key FROM idempotency_records WHERE user_id=$1 AND key=$2",[ids[0],rollbackKey])).rowCount,0);
      await admin.query("UPDATE users SET balance_version=5 WHERE id=$1",[ids[0]]);
      // Different keys still contend on the same version; only one target can win.
      const competing=await Promise.all(["5","10"].map(target=>fetch(base+path,{method:"POST",headers:{
        "content-type":"application/json",authorization:"Bearer "+token,...idem()},body:JSON.stringify({target_balance_idr:target,expected_version:"5"})})));
      assert.deepEqual(competing.map(r=>r.status).sort(),[201,409]);
      await api(path,201,post({target_balance_idr:"0",expected_version:"6"},idem()));
    });
    await t.test("037 monthly, backdated history, zeros, rounding and archives",async()=>{
      const m=(await api("/reports/monthly",200)).data;assert.equal(m.expense_idr,"60");
      assert.equal(m.comparison.status,"no_baseline");assert.equal(m.categories.find(c=>c.id===category).percentage,"100.00");
      const list=(await api("/reports/expense-history",200)).data;
      assert.equal(list.length,4);assert.deepEqual(list.map(v=>v.expense_idr),["40","0","0","60"]);
      assert.equal((await api("/reports/monthly?month="+list[1].month,200)).data.comparison.change_percent,"-100.00");
      assert.equal((await api("/reports/monthly?month="+list[2].month,200)).data.comparison.status,"no_expense");
      await api("/reports/monthly?month=9999-12",422);
      await create(13,dates.today,archived);
      await admin.query("UPDATE categories SET archived_at=now() WHERE id=$1",[archived]);
      const report=await api("/reports/monthly",200);
      assert.ok(report.meta.as_of.endsWith("Z"));
      assert.deepEqual(report.data.categories.find(x=>x.id===archived),
        {id:archived,name:archived,icon_key:"test",expense_idr:"13",percentage:"17.81",is_archived:true});
    });
    await t.test("038 dashboard sees coherent totals and five latest across periods",async()=>{
      const read=await api("/dashboard",200);
      assert.equal(read.data.summary.expense_idr,"73");assert.equal(read.data.balance.balance_idr,"-13");
      assert.equal(read.data.recent_transactions.length,5);assert.equal(read.data.recent_transactions.at(-1).id,oldId);
      assert.equal(read.data.expense_categories.length,2);
      const [concurrent]=await Promise.all([api("/dashboard",200),create(7)]);
      const x=concurrent.data;assert.equal(BigInt(x.balance.balance_idr)+BigInt(x.summary.expense_idr),60n);
      const end=await api("/dashboard",200);assert.equal(end.data.recent_transactions.length,5);
      assert.ok(!end.data.recent_transactions.some(t=>t.id===oldId));
    });
    await t.test("039/040 stable ETags, conditional edits, rollback, replay after deletion",async()=>{
      const path="/transactions/"+firstId;
      const read=await api(path,200);const tag=read.headers.get("etag");
      assert.match(tag,/^"tx1-[\w-]{43}"$/);assert.equal(read.meta,undefined);
      assert.equal((await api(path,200)).headers.get("etag"),tag);
      await api(path,404,{auth:other});await api(path,428,{method:"DELETE",headers:idem()});
      await admin.query("UPDATE categories SET name=upper(name) WHERE id=$1",[category]);
      const now=(await api(path,200)).headers.get("etag");
      // UUID fixture names can consist entirely of digits, so use a distinct suffix if needed.
      if(now===tag){await admin.query("UPDATE categories SET name=name||' test',name_key=name_key||' test' WHERE id=$1",[category]);}
      const active=(await api(path,200)).headers.get("etag");assert.notEqual(active,tag);
      await api(path,422,patch(active,{}));
      const balanceVersion=(await api("/balance",200)).data.balance_version;
      await admin.query("UPDATE users SET balance_version=9223372036854775807 WHERE id=$1",[ids[0]]);
      await api(path,500,patch(active,{note:"must roll back"}));
      assert.equal((await api(path,200)).headers.get("etag"),active);
      await admin.query("UPDATE users SET balance_version=$2 WHERE id=$1",[ids[0],balanceVersion]);
      const extra=await create(1);
      assert.equal((await api(path,200)).headers.get("etag"),active);
      const e=(await api("/transactions/"+extra,200)).headers.get("etag");
      await api("/transactions/"+extra,204,{method:"DELETE",headers:{...idem(),"If-Match":e}});
      await api(path,412,patch(tag,{note:"old"}));
      const bad=await api(path,422,patch(active,{category_id:archived}));assert.equal(bad.error.code,"VALIDATION_ERROR");
      const k=randomUUID(),body={type:"income",amount_idr:"25",note:"edit",transaction_date:dates.old};
      const changed=await api(path,200,patch(active,body,k));assert.equal(changed.data.id,firstId);
      assert.equal((await api(path,200,patch(active,body,k))).data.replayed,true);
      await api(path,409,patch(active,{...body,subcategory_id:null},k));
      const next=(await api(path,200)).headers.get("etag");
      const race=await Promise.all(["one","two"].map(note=>fetch(base+path,{method:"PATCH",headers:{
        "content-type":"application/json",authorization:"Bearer "+token,"If-Match":next,...idem()},body:JSON.stringify({note})})));
      assert.deepEqual(race.map(r=>r.status).sort(),[200,412]);
      const last=(await api(path,200)).headers.get("etag"),del= {method:"DELETE",headers:{...idem(),"If-Match":last}};
      await api(path,204,del);await api(path,404);
      assert.equal((await api(path,200,del)).data.operation,"delete_transaction");
      assert.equal((await api("/reports/monthly?month="+dates.old.slice(0,7),200)).data.income_idr,"0");
    });
    await t.test("041 profile and logout only the current session",async()=>{
      const second=await login(0);
      const profile=(await api("/account",200)).data;
      assert.deepEqual(Object.keys(profile).sort(),["created_at","email","email_verified","id","timezone"]);
      assert.equal(profile.email,emails[0]);
      await api("/auth/logout",204,{method:"POST"});await api("/account",401);await api("/categories",401);
      token=second;await api("/account",200);
    });
    await t.test("042 reset codes, distinct purpose, one-use grant and session revocation",async()=>{
      const oldToken=await login(0);
      const p="/auth/password-reset/", email=emails[0],pw=randomBytes(24).toString("hex");
      const start=await api(p+"request",202,post({email}));
      const invisible=await api(p+"request",202,post({email:foreign}));assert.deepEqual(start.data,invisible.data);
      await api(p+"request",429,post({email}));
      const seen=new Set();
      async function code(){
        for(let n=0;n<80;n++){
          for(const f of await readdir(mailbox)){
            if(seen.has(f)||!f.endsWith(".eml"))continue;
            const text=await readFile(join(mailbox,f),"utf8");if(!text.includes("To: "+email+"\r\n"))continue;
            const m=/Kode reset Anda: (\d{6})/.exec(text);if(m){seen.add(f);return m[1];}
          }
          await delay(25);
        }
        throw Error("Email reset belum diterima");
      }
      const initial=await code();
      await api("/auth/email-verification/verify",422,post({email,code:initial}));
      await admin.query("UPDATE rate_limit_events SET occurred_at=occurred_at-interval '61 seconds',expires_at=expires_at-interval '61 seconds' WHERE subject_digest=$1",
        [verificationSubjects(cfg,email,"password_reset").issue]);
      await api(p+"request",202,post({email}));const latest=await code();
      await api(p+"verify",422,post({email,code:initial}));
      const grant=(await api(p+"verify",200,post({email,code:latest}))).data;
      assert.equal(grant.expires_in_seconds,600);
      await api(p+"verify",422,post({email,code:latest}));
      await api("/categories",401,{auth:grant.reset_token});
      await api(p+"complete",422,post({reset_token:grant.reset_token,new_password:"short"}));
      await api(p+"complete",422,post({reset_token:grant.reset_token,new_password:"1234567"}));
      const input={reset_token:grant.reset_token,new_password:pw};
      await api(p+"complete",422,post({...input,reset_token:randomBytes(32).toString("base64url")}));
      // Temporarily expire this fixture grant and verify it cannot change the password.
      const d=createHash("sha256").update(grant.reset_token).digest();
      await admin.query("UPDATE password_reset_authorizations SET expires_at=now()-interval '1 second' WHERE token_hash=$1",[d]);
      await api(p+"complete",422,post(input));
      await admin.query("UPDATE password_reset_authorizations SET expires_at=now()+interval '10 minutes' WHERE token_hash=$1",[d]);
      // Run the actual reset statements on a runtime transaction and fail immediately before commit.
      const client=new pg.Client({connectionString:runtime});
      await client.connect();
      try{
        const query=(strings,...args)=>client.query(strings.reduce((q,s,i)=>q+(i?"$"+i:"")+s,""),args);
        const db={$queryRaw:async(...args)=>(await query(...args)).rows,$executeRaw:async(...args)=>(await query(...args)).rowCount};
        db.$transaction=async work=>{
          await client.query("BEGIN");
          try{assert.equal(await work(db),true);throw Error("fixture rollback");}
          finally{await client.query("ROLLBACK");}
        };
        await assert.rejects(completeReset(db,cfg,grant.reset_token,pw),/fixture rollback/);
        await api("/categories",200,{auth:oldToken});
      }finally{await client.end();}
      const race=await Promise.all([1,2].map(()=>fetch(base+p+"complete",{method:"POST",headers:{"content-type":"application/json"},body:JSON.stringify(input)})));
      assert.deepEqual(race.map(r=>r.status).sort(),[200,422]);await api(p+"complete",422,post(input));
      await api("/account",401,{auth:oldToken});await api("/account",401);
      await api("/auth/login",401,post({email,password}));token=await login(0,pw);await api("/categories",200);
    });
  } finally {
    try {
      if(server){server.kill();await stopped;}
      await admin.query("DELETE FROM users WHERE id=ANY($1::uuid[])",[ids]);
      await admin.query("DELETE FROM categories WHERE id=$1",[child]);
      await admin.query("DELETE FROM categories WHERE id=ANY($1::uuid[])",[[category,archived]]);
      const digests=[verificationSubjects(cfg,foreign).source,...[...emails,foreign].flatMap(email=>[
        verificationSubjects(cfg,email,"password_reset").issue,loginSubject(email,cfg.source,key)])];
      await admin.query("DELETE FROM rate_limit_events WHERE subject_digest=ANY($1::bytea[])",[digests]);
      for(const file of await readdir(mailbox))await unlink(join(mailbox,file));
      await rmdir(mailbox);await rmdir(join(directory,"ArthaMuda"));await rmdir(directory);
    } finally {await admin.end();}
  }
});
