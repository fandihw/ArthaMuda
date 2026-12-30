import test from "node:test";
import assert from "node:assert/strict";
import { randomBytes,randomUUID,createHash } from "node:crypto";
import { readFile,writeFile,mkdtemp,readdir,unlink,rmdir } from "node:fs/promises";
import { join } from "node:path";
import { pathToFileURL } from "node:url";
import { spawn,execFileSync } from "node:child_process";
import { once } from "node:events";
import { setTimeout as delay } from "node:timers/promises";
import pg from "pg";
import argon2 from "argon2";
import { PrismaPg } from "@prisma/adapter-pg";
import { PrismaClient } from "../src/generated/prisma/client.ts";
import { reconcileAccount } from "../src/modules/account/reconcile.ts";
import { markerStore } from "../src/modules/account/marker-store.ts";
import { verificationSubjects } from "../src/modules/auth/verification.ts";

test("TASK-043 local deletion and marker recovery",async t=>{
  for(const [name,role] of [["DATABASE_URL","arthamuda_dev_user"],["MIGRATION_URL","postgres"]]){
    const url=new URL(process.env[name]); assert.equal(url.host,"localhost:5432");assert.equal(url.pathname,"/arthamuda_dev");assert.equal(url.username,role);
  }
  const root=join(process.env.LOCALAPPDATA,"ArthaMuda"),profile=join(root,"seaweedfs");
  const bucket="arthamuda-deletion-markers-fixture";
  process.env.DELETION_PROFILE_DIR=profile;process.env.DELETION_BUCKET=bucket;
  const store=await markerStore();
  const folder=await mkdtemp(join(root,"qa-deletion-"));
  const hook=join(folder,"faults.mjs"),mode=join(folder,"mode");
  const ids=Array.from({length:5},()=>randomUUID());
  const [a,b,c,d,e]=ids,emails=ids.map(id=>id+"@example.invalid");
  const password=randomBytes(24).toString("hex"),limiterKey=randomBytes(32);
  const hash=await argon2.hash(password,{type:argon2.argon2id});
  const admin=new pg.Client({connectionString:process.env.MIGRATION_URL});
  const db=new PrismaClient({adapter:new PrismaPg({connectionString:process.env.DATABASE_URL})});
  const guard="qa_deletion_"+a.replaceAll("-","");
  const tables=["users","sessions","transactions","balance_adjustments","email_verification_challenges","password_reset_authorizations","idempotency_records","account_deletion_checks"];
  const countSql=tables.map((table,i)=>'SELECT '+i+' AS seq,count(*)::int n FROM '+table+' WHERE '+(table==="users"?"id":"user_id")+'=$1').join(' UNION ALL ')+' ORDER BY seq';
  const state=async id=>(await admin.query(countSql,[id])).rows.map(row=>row.n);
  const snapshot=async()=>createHash("sha256").update(JSON.stringify((await admin.query("SELECT * FROM categories ORDER BY id")).rows)).digest("hex");
  let child,exit,newId,category,initial;
  const tokens=new Map();
  async function seed(id){
    const email=id+"@example.invalid",challenge=randomUUID(),token=randomBytes(32).toString("base64url");
    await admin.query("INSERT INTO users(id,email,password_hash,timezone,email_verified_at) VALUES ($1,$2,$3,'Asia/Jakarta',now())",[id,email,hash]);
    await admin.query("INSERT INTO sessions(id,user_id,token_hash,expires_at) VALUES ($1,$2,$3,now()+interval '168 hours')",[randomUUID(),id,createHash("sha256").update(token).digest()]);
    tokens.set(id,token);
    await admin.query("INSERT INTO transactions(id,user_id,category_id,type,amount_idr,transaction_date,transaction_time) VALUES ($1,$2,$3,'expense',1,current_date,'12:00')",[randomUUID(),id,category]);
    await admin.query("INSERT INTO balance_adjustments(id,user_id,balance_before_idr,delta_idr,balance_after_idr,idempotency_key) VALUES ($1,$2,0,1,1,$3)",[randomUUID(),id,randomUUID()]);
    await admin.query("INSERT INTO idempotency_records(user_id,operation,key,fingerprint_version,request_digest,changed) VALUES($1,'test',$2,'idem1',$3,true)",[id,randomUUID(),randomBytes(32)]);
    await admin.query("INSERT INTO email_verification_challenges(id,user_id,email,purpose,code_digest,sent_at,expires_at) VALUES($1,$2,$3,'password_reset',$4,now(),now()+interval '10 minutes')",[challenge,id,email,randomBytes(32)]);
    await admin.query("INSERT INTO password_reset_authorizations(id,user_id,challenge_id,token_hash,expires_at) VALUES($1,$2,$3,$4,now()+interval '10 minutes')",[randomUUID(),id,challenge,randomBytes(32)]);
  }
  async function api(id,path="/account/deletion",body={password,confirmation:"DELETE_ACCOUNT"},method="POST"){
    const r=await fetch("http://127.0.0.1:49343/api/v1"+path,{method,headers:{"content-type":"application/json",...(id?{authorization:"Bearer "+tokens.get(id)}:{})},body:method==="POST"?JSON.stringify(body):undefined});
    const reqId=r.headers.get("x-request-id");assert.ok(reqId);
    if(r.status===204){assert.equal(await r.text(),"");return {status:204};}
    const json=await r.json();if(json.meta)assert.equal(json.meta.request_id,reqId);
    return {status:r.status,code:json.error?.code};
  }
  await admin.connect();
  try{
    initial=await snapshot();category=(await admin.query("SELECT id FROM categories WHERE parent_id IS NULL LIMIT 1")).rows[0].id;
    for(const id of ids){assert.equal(await store.confirmed(id),false);await seed(id);}
    const other=await state(b);
    await writeFile(mode,"normal");
    // Intercept only this test server's fixture transport. Production never loads this module.
    await writeFile(hook,`import {readFile} from 'node:fs/promises';
const transport=globalThis.fetch;
globalThis.fetch=async(input,opts)=>{
 const url=typeof input==='string'?input:input.url??String(input);
 if(!url.startsWith('http://127.0.0.1:8334/${bucket}/'))return transport(input,opts);
 const mode=await readFile(${JSON.stringify(mode)},'utf8');
 if(mode==='offline')throw new TypeError('fixture transport offline');
 if(mode==='unknown' && opts?.method==='GET')throw new DOMException('fixture confirmation unavailable','TimeoutError');
 const result=await transport(input,opts);
 if(['unknown','lost'].includes(mode) && opts?.method==='PUT'){await result.arrayBuffer();throw new TypeError('fixture response lost');}
 return result;
};`);
    const env={...process.env,LOCALAPPDATA:folder,LOGIN_LIMITER_KEY:limiterKey.toString("hex"),LOGIN_SOURCE_MODE:"loopback",EMAIL_DELIVERY_MODE:"local-eml",VERIFICATION_CODE_KEY:randomBytes(32).toString("hex"),NEXT_TELEMETRY_DISABLED:"1"};
    delete env.MIGRATION_URL;
    child=spawn(process.execPath,["--import",pathToFileURL(hook).href,"node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p","49343"],{env,windowsHide:true,stdio:["ignore","pipe","pipe"]});
    exit=once(child,"exit"); let ready=false;
    child.stdout.on("data",b=>{if(/Ready in/i.test(b.toString()))ready=true});child.stderr.resume();
    for(let i=0;i<150&&!ready && child.exitCode===null;i++)await delay(100);
    assert.ok(ready);
    await t.test("authorization and storage unavailable before marker",async()=>{
      assert.equal((await api(null)).status,401);
      assert.equal((await api(a,undefined,{password,confirmation:"wrong"})).status,422);
      assert.deepEqual(await api(a,undefined,{password:"wrong",confirmation:"DELETE_ACCOUNT"}),{status:403,code:"REAUTHENTICATION_FAILED"});
      assert.equal(await store.confirmed(a),false);assert.equal((await state(a)).at(-1),0);
      await writeFile(mode,"offline");assert.equal((await api(a)).status,503);assert.equal(await store.confirmed(a),false);assert.equal((await state(a))[0],1);
    });
    await t.test("lost PUT reply, confirmed deletion, register same email and restore A/B/C",async()=>{
      await writeFile(mode,"lost");assert.equal((await api(a)).status,204);assert.equal(await store.confirmed(a),true);
      assert.deepEqual(await state(a),tables.map(()=>0));assert.equal((await api(a)).status,401);
      await writeFile(mode,"normal");
      // Restore fixture A with its original UUID and full private rows, then replay the marker twice.
      await seed(a);assert.equal(await reconcileAccount(db,a),true);assert.equal(await reconcileAccount(db,a),true);
      assert.deepEqual(await state(a),tables.map(()=>0));
      assert.equal((await api(null,"/auth/register",{email:emails[0],password,timezone:"Asia/Jakarta"})).status,202);
      newId=(await admin.query("SELECT id FROM users WHERE email=$1",[emails[0]])).rows[0].id;assert.notEqual(newId,a);
      assert.equal(await reconcileAccount(db,newId),false);
      assert.equal(await reconcileAccount(db,a),true);
      assert.equal((await state(newId))[0],1);assert.deepEqual(await state(b),other);
    });
    await t.test("unconfirmed response and database failure reconciled after marker",async()=>{
      await writeFile(mode,"unknown");assert.equal((await api(c)).status,503);assert.equal(await store.confirmed(c),true);assert.equal((await state(c))[0],1);
      await writeFile(mode,"normal");
      await admin.query('CREATE TABLE '+guard+'(id uuid PRIMARY KEY REFERENCES users(id) ON DELETE RESTRICT)');
      await admin.query('INSERT INTO '+guard+' VALUES ($1)',[d]);
      assert.equal((await api(d)).status,503);assert.equal(await store.confirmed(d),true);
      assert.deepEqual((await state(d)).slice(0,-1),other.slice(0,-1));await admin.query('DROP TABLE '+guard);
      for(let i=0;i<95 && ((await state(d))[0] || (await state(c))[0]);i++)await delay(1000);
      assert.deepEqual(await state(c),tables.map(()=>0));assert.deepEqual(await state(d),tables.map(()=>0));
    });
    await t.test("parallel deletion, old session and isolation",async()=>{
      const results=(await Promise.all([api(e),api(e)])).map(r=>r.status);
      assert.ok(results.includes(204)&&results.every(s=>s===204 || s===401),String(results));
      assert.equal(await store.confirmed(e),true);assert.deepEqual(await state(e),tables.map(()=>0));
      assert.equal((await api(e)).status,401);assert.equal((await api(b,"/categories",undefined,"GET")).status,200);
      assert.deepEqual(await state(b),other);assert.equal(await snapshot(),initial);
    });
  }finally{
    if(child){child.kill();await exit;}
    try{
      await admin.query("DROP TABLE IF EXISTS "+guard);
      await admin.query("DELETE FROM users WHERE id=ANY($1::uuid[])",[[...ids,...(newId?[newId]:[])]]);
      const subjects=verificationSubjects({limiterKey,source:"127.0.0.1"},emails[0]);
      await admin.query("DELETE FROM rate_limit_events WHERE subject_digest=ANY($1::bytea[])",[[subjects.source,subjects.issue]]);
      const maint=JSON.parse(await readFile(join(profile,"s3.json"))).identities.find(i=>i.name===bucket+"-maintenance").credentials[0];
      for(const id of ids){
        const status=execFileSync("curl.exe",["--noproxy","*","--config","-","--aws-sigv4","aws:amz:us-east-1:s3","-sS","-X","DELETE","-o","NUL","-w","%{http_code}","http://127.0.0.1:8333/"+bucket+"/"+id],{encoding:"utf8",input:'user = "'+maint.accessKey+':'+maint.secretKey+'"\n'});
        assert.equal(status,"204");assert.equal(await store.confirmed(id),false);
      }
      const mailbox=join(folder,"ArthaMuda","verification-mail");
      for(const f of await readdir(mailbox).catch(()=>[]))await unlink(join(mailbox,f));
      for(const p of [mailbox,join(folder,"ArthaMuda")])await rmdir(p).catch(err=>{if(err.code!=="ENOENT")throw err;});
      await unlink(hook);await unlink(mode);await rmdir(folder);assert.equal(await snapshot(),initial);
    }finally{await db.$disconnect();await admin.end();}
  }
});
