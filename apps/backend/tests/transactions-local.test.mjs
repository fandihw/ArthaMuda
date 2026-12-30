import test from "node:test";
import assert from "node:assert/strict";
import { createHash, randomBytes, randomUUID } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { setTimeout as delay } from "node:timers/promises";
import pg from "pg";
import argon2 from "argon2";
import { createTransaction } from "../src/modules/finance/create-transaction.ts";
import { createInput } from "../src/modules/finance/create-input.ts";

function localUrl(name, role) {
  const u = new URL(process.env[name]);
  assert.ok(u.protocol === "postgresql:" && u.hostname === "localhost" && u.port === "5432" &&
    u.pathname === "/arthamuda_dev" && u.username === role && !u.search && !u.hash);
  return u.href;
}

test("verified users create and replay transactions on the local build", async () => {
  const admin = new pg.Client({connectionString:localUrl("MIGRATION_URL","postgres")});
  const runtime = new pg.Client({connectionString:localUrl("DATABASE_URL","arthamuda_dev_user")});
  const users = [randomUUID(),randomUUID()];
  const archived = randomUUID();
  const password = randomBytes(24).toString("hex");
  const base = "http://127.0.0.1:49334/api/v1";
  let server, stopped;
  await admin.connect();
  try {
    await runtime.connect();
    const hash=await argon2.hash(password,{type:argon2.argon2id,memoryCost:19456,timeCost:2,parallelism:1});
    const zones=["Etc/GMT+12","Pacific/Kiritimati"];
    for(const [i,id] of users.entries()) await admin.query(
      "INSERT INTO users(id,email,password_hash,timezone,email_verified_at) VALUES($1,$2,$3,$4,now())",
      [id,id+"@example.invalid",hash,zones[i]]);
    await admin.query("INSERT INTO categories(id,name,name_key,icon_key,color_key,archived_at) VALUES($1,$2,$2,'test','test',now())",[archived,archived]);
    const env={...process.env,NEXT_TELEMETRY_DISABLED:"1"};
    for(const name of ["MIGRATION_URL","PGPASSWORD","PGUSER"])delete env[name];
    server=spawn(process.execPath,["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p","49334"],
      {env,windowsHide:true,stdio:["ignore","pipe","pipe"]});
    stopped=once(server,"exit");
    let ready=false;
    server.stdout.on("data",b=>{if(/Ready in/i.test(b.toString()))ready=true;});server.stderr.resume();
    for(let i=0;i<150&&!ready&&server.exitCode===null;i++)await delay(100);
    assert.ok(ready,"Server lokal belum siap");
    const tokens=[];
    for(const id of users){
      const r=await fetch(base+"/auth/login",{method:"POST",headers:{"content-type":"application/json"},
        body:JSON.stringify({email:id+"@example.invalid",password})});
      assert.equal(r.status,200);tokens.push((await r.json()).data.session_token);
    }
    const catalog=await fetch(base+"/categories",{headers:{authorization:"Bearer "+tokens[0]}});
    assert.equal(catalog.status,200);
    const items=(await catalog.json()).data;
    const root=items.find(x=>x.name==="Makan & Minum"&&!x.parent_id);
    const child=items.find(x=>x.name==="Cafe"&&x.parent_id===root.id);
    const dates=(await admin.query("SELECT to_char(now() AT TIME ZONE $1,'YYYY-MM-DD') AS west,to_char(now() AT TIME ZONE $2,'YYYY-MM-DD') AS east",zones)).rows[0];
    assert.ok(dates.west<dates.east);
    const income={type:"income",amount_idr:"100000",category_id:root.id,transaction_date:dates.west,transaction_time:"23:59:59"};
    const expense={...income,type:"expense",amount_idr:"45000",subcategory_id:child.id,note:" Makan siang "};
    async function send(input,key=randomUUID(),token=tokens[0],options={}){
      const headers={"content-type":"application/json"};
      if(token)headers.authorization="Bearer "+token;
      if(key!==null)headers["idempotency-key"]=key;
      const r=await fetch(base+"/transactions",{method:"POST",headers,body:JSON.stringify(input),...options});
      const body=await r.json();
      assert.ok(body.meta.request_id);assert.equal(r.headers.get("x-request-id"),body.meta.request_id);
      return {status:r.status,...body};
    }
    async function state(){
      const q=await admin.query(`SELECT balance_version::int AS version,
        (SELECT count(*)::int FROM transactions WHERE user_id=u.id) AS rows,
        (SELECT count(*)::int FROM idempotency_records WHERE user_id=u.id) AS proofs,
        (SELECT coalesce(sum(CASE WHEN type='income' THEN amount_idr ELSE -amount_idr END),0)::text
          FROM transactions WHERE user_id=u.id) AS balance FROM users u WHERE id=$1`,[users[0]]);
      return q.rows[0];
    }
    const incomeKey=randomUUID(), expenseKey=randomUUID();
    const first=await send(income,incomeKey);assert.equal(first.status,201);
    assert.equal(first.data.subcategory,null);assert.equal(first.data.note,null);
    const same=await send({...income,note:"   ",subcategory_id:null},incomeKey);
    assert.equal(same.status,200);assert.equal(same.data.resource_id,first.data.id);
    const race=await Promise.all([send(expense,expenseKey),send(expense,expenseKey)]);
    assert.deepEqual(race.map(r=>r.status).sort(),[200,201]);
    const created=race.find(r=>r.status===201).data;
    assert.deepEqual(created,{...expense,id:created.id,created_at:created.created_at,updated_at:created.updated_at,
      category:{id:root.id,name:root.name,icon_key:root.icon_key,is_archived:false},
      subcategory:{id:child.id,name:child.name,icon_key:child.icon_key,is_archived:false}});
    assert.ok(/^\d{4}-.*Z$/.test(created.created_at));assert.equal(created.created_at,created.updated_at);
    const replay=await send(Object.fromEntries(Object.entries(expense).reverse()),expenseKey);
    assert.deepEqual(replay.data,{replayed:true,operation:"create_transaction",resource_id:created.id,changed:true});
    const conflict=await send({...expense,amount_idr:"46000"},expenseKey);
    assert.equal(conflict.status,409);assert.equal(conflict.error.code,"IDEMPOTENCY_KEY_REUSED");
    const expected={version:2,rows:2,proofs:2,balance:"55000"};assert.deepEqual(await state(),expected);
    const stored=(await admin.query("SELECT version::int,amount_idr::text,user_id FROM transactions WHERE id=$1",[created.id])).rows[0];
    assert.deepEqual(stored,{version:1,amount_idr:"45000",user_id:users[0]});
    const other=await send({...income,amount_idr:"999999999999",transaction_date:dates.east,note:"a".repeat(500)},expenseKey,tokens[1]);
    assert.equal(other.status,201);assert.equal(other.data.amount_idr,"999999999999");
    for(const change of [{amount_idr:"0"},{amount_idr:123},{amount_idr:"1000000000000"},{note:"a".repeat(501)},
      {transaction_date:dates.east},{transaction_date:"2025-02-30"},{transaction_time:"24:00:00"},
      {category_id:archived},{category_id:child.id},{subcategory_id:items.find(x=>x.parent_id&&x.parent_id!==root.id).id},
      {user_id:users[1]}])assert.equal((await send({...income,...change})).status,422);
    for(const [key,code] of [[null,"IDEMPOTENCY_KEY_MISSING"],["bad","IDEMPOTENCY_KEY_INVALID"]]){
      const r=await send(income,key);assert.equal(r.status,400);assert.equal(r.error.code,code);
    }
    assert.equal((await send(income,randomUUID(),null)).status,401);
    assert.equal((await send(income,randomUUID(),tokens[0],{body:"{"})).status,400);
    assert.equal((await send(income,randomUUID(),tokens[0],{body:"x".repeat(16385)})).status,413);
    assert.equal((await send(income,randomUUID(),tokens[0],{headers:{authorization:"Bearer "+tokens[0],"idempotency-key":randomUUID(),"content-type":"text/plain"}})).status,415);
    await admin.query("BEGIN");
    try {
      await admin.query("SELECT id FROM users WHERE id=$1 FOR UPDATE",[users[0]]);
      const locked=await send(income);assert.equal(locked.status,409);assert.equal(locked.error.code,"OPERATION_IN_PROGRESS");
    } finally {await admin.query("ROLLBACK");}
    // Inject failure after the row and balance update on a real runtime transaction.
    const query=(strings,...args)=>runtime.query(strings.reduce((sql,part,i)=>sql+(i?"$"+i:"")+part,""),args);
    const db={$queryRaw:async(...args)=>(await query(...args)).rows,
      $executeRaw:async(...args)=>{
        if(args[0].join("").includes("INSERT INTO public.idempotency_records"))throw Error("fixture rollback");
        return (await query(...args)).rowCount;
      }};
    db.$transaction=async work=>{
      await runtime.query("BEGIN");
      try{const result=await work(db);await runtime.query("COMMIT");return result;}
      catch(e){await runtime.query("ROLLBACK");throw e;}
    };
    await assert.rejects(createTransaction(db,createHash("sha256").update(tokens[0]).digest(),
      randomUUID(),createInput.parse(income)),/fixture rollback/);
    assert.deepEqual(await state(),expected);
    await admin.query("DELETE FROM transactions WHERE id=$1 AND user_id=$2",[created.id,users[0]]);
    assert.deepEqual((await send(expense,expenseKey)).data,replay.data);
    assert.equal((await state()).rows,1);
    await admin.query("UPDATE sessions SET revoked_at=now() WHERE user_id=$1",[users[0]]);
    assert.equal((await send(income,incomeKey)).status,401);
  } finally {
    try{
      if(server){server.kill();await stopped;}
      await admin.query("DELETE FROM users WHERE id=ANY($1::uuid[])",[users]);
      await admin.query("DELETE FROM categories WHERE id=$1",[archived]);
    }finally{await runtime.end();await admin.end();}
  }
});
