import assert from "node:assert/strict";
import test from "node:test";
import { randomUUID, randomBytes, createHash } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { readFile } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import pg from "pg";
import argon2 from "argon2";
import { login, loginSubject } from "../src/modules/auth/login.ts";

function target(variable, role) {
  const u = new URL(process.env[variable]);
  assert.ok(u.protocol === "postgresql:" && u.hostname === "localhost" && u.port === "5432" &&
    u.pathname === "/arthamuda_dev" && u.username === role && !u.search && !u.hash, "Target harus database lokal");
  return u.href;
}

test("login, limiter, transaction rollback and catalog over HTTP", async () => {
  const admin = new pg.Client({connectionString:target("MIGRATION_URL","postgres")});
  const runtime = new pg.Client({connectionString:target("DATABASE_URL","arthamuda_dev_user")});
  const ids = Array.from({length:3},()=>randomUUID());
  const emails = ids.map(id=>id+"+qa@example.invalid");
  const missing = randomUUID()+"@example.invalid";
  const key = Buffer.from(process.env.LOGIN_LIMITER_KEY,"hex");
  const subjects = [...emails,missing].map(email=>loginSubject(email,"127.0.0.1",key));
  const alternate = loginSubject(emails[0],"127.0.0.2",key);
  const password = " "+randomBytes(20).toString("hex")+" ";
  let server, stopped;
  await admin.connect();
  try {
    await runtime.connect();
    const hash = await argon2.hash(password,{type:argon2.argon2id,memoryCost:19456,timeCost:2,parallelism:1});
    for (const [i,id] of ids.entries()) await admin.query(
      "INSERT INTO users(id,email,password_hash,timezone,email_verified_at) VALUES($1,$2,$3,'Asia/Jakarta',$4)",
      [id,emails[i],hash,i===1?null:new Date()]);
    const env = {...process.env,NEXT_TELEMETRY_DISABLED:"1"};
    for(const name of ["MIGRATION_URL","PGPASSWORD","PGUSER","LOCAL_DB_CHECK"]) delete env[name];
    server=spawn(process.execPath,["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p","49332"],
      {env,windowsHide:true,stdio:["ignore","pipe","pipe"]});
    stopped=once(server,"exit");
    let ready=false;
    server.stdout.on("data",chunk=>{if(/Ready in/i.test(chunk.toString()))ready=true;});
    server.stderr.resume();
    for(let n=0;n<150&&!ready&&server.exitCode===null;n++)await delay(100);
    assert.ok(ready,"Server lokal gagal siap");
    const base="http://127.0.0.1:49332/api/v1";
    async function post(body, headers={}, options={}) {
      const r=await fetch(base+"/auth/login",{method:"POST",headers:{"content-type":"application/json",...headers},body,...options});
      const json=await r.json();
      assert.ok(json.meta.request_id);
      assert.equal(json.meta.request_id,r.headers.get("x-request-id"));
      assert.match(r.headers.get("cache-control"),/no-store/);
      if(r.status!==200)assert.ok(!json.data && !JSON.stringify(json).includes("session_token"));
      return {status:r.status, result:json, retry:Number(r.headers.get("retry-after"))};
    }
    const send=(email,pw,headers)=>post(JSON.stringify({email,password:pw}),headers);
    for(const [body,headers,expected] of [["{",{},400],["{}",{"content-type":"text/plain"},415],
      ["x".repeat(16385),{},413],["{}",{},422],['{"email":42,"password":"x"}',{},422],
      [JSON.stringify({email:emails[0],password,extra:1}),{},422]])assert.equal((await post(body,headers)).status,expected);
    const chunked=async function*(){yield "x".repeat(8192);yield "y".repeat(8193);};
    assert.equal((await post(chunked(),{},{duplex:"half"})).status,413);
    const success=await send(" "+emails[0].toUpperCase()+" ",password);
    assert.equal(success.status,200);
    const data=success.result.data;
    assert.deepEqual(Object.keys(data).sort(),["expires_at","session_token","token_type","user"]);
    assert.deepEqual(data.user,{id:ids[0],email:emails[0],email_verified:true,timezone:"Asia/Jakarta"});
    assert.equal(data.token_type,"Bearer");
    assert.ok(/^[A-Za-z0-9_-]{43}$/.test(data.session_token));
    const digest=createHash("sha256").update(data.session_token).digest();
    const stored=await admin.query("SELECT id,expires_at,expires_at-issued_at=interval '168 hours' AS ttl FROM sessions WHERE token_hash=$1 AND user_id=$2",[digest,ids[0]]);
    assert.equal(stored.rowCount,1);
    assert.ok(stored.rows[0].ttl);
    assert.equal(data.expires_at,stored.rows[0].expires_at.toISOString());
    const catalog=()=>fetch(base+"/categories",{headers:{authorization:"Bearer "+data.session_token}});
    const read=await catalog();
    assert.equal(read.status,200);
    const items=(await read.json()).data;
    const expected=(await admin.query("SELECT id,parent_id,name,icon_key FROM categories ORDER BY id")).rows;
    assert.equal(expected.length,63);
    assert.deepEqual(items.sort((a,b)=>a.id.localeCompare(b.id)),expected);
    await admin.query("UPDATE sessions SET revoked_at=now() WHERE id=$1",[stored.rows[0].id]);
    assert.equal((await catalog()).status,401);
    await admin.query("UPDATE sessions SET revoked_at=NULL, issued_at=now()-interval '169 hours',expires_at=now()-interval '1 hour' WHERE id=$1",[stored.rows[0].id]);
    assert.equal((await catalog()).status,401);
    const unknown=await send(missing,password), wrong=await send(emails[0],password.trim());
    assert.equal(unknown.status,401);assert.equal(wrong.status,401);
    assert.deepEqual(unknown.result.error,wrong.result.error);
    assert.equal(wrong.result.error.code,"INVALID_CREDENTIALS");
    const unverified=await send(emails[1],password);
    assert.equal(unverified.status,403);
    assert.equal(unverified.result.error.code,"EMAIL_NOT_VERIFIED");
    for(let i=1;i<9;i++)assert.equal((await send(emails[0],"incorrect")).status,401);
    const race=await Promise.all([send(emails[0],"incorrect"),send(emails[0],"incorrect")]);
    assert.deepEqual(race.map(x=>x.status).sort(),[401,429]);
    const blocked=await send(emails[0],password,{"X-Forwarded-For":"192.0.2.77","X-Real-IP":"192.0.2.78"});
    assert.equal(blocked.status,429);assert.equal(blocked.result.error.code,"RATE_LIMITED");
    assert.ok(blocked.retry>0&&blocked.retry<=900);
    assert.equal((await admin.query("SELECT id FROM rate_limit_events WHERE subject_digest=$1",[subjects[0]])).rowCount,10);
    assert.equal((await admin.query("SELECT id FROM rate_limit_events WHERE subject_digest=$1",[subjects[1]])).rowCount,0);
    assert.equal((await admin.query("SELECT id FROM sessions WHERE user_id=ANY($1::uuid[])",[ids])).rowCount,1);
    assert.equal((await send(emails[2],password)).status,200);

    // Exercise the same use case on a real runtime connection; force a failure before commit.
    const query=(strings,...args)=>runtime.query(strings.reduce((sql,part,i)=>sql+(i?"$"+i:"")+part,""),args);
    const db={$queryRaw:async(...args)=>(await query(...args)).rows,$executeRaw:async(...args)=>(await query(...args)).rowCount};
    let abort=true;
    db.$transaction=async(work)=>{
      await runtime.query("BEGIN");
      try {
        const result=await work(db);
        if(abort){assert.equal(result.status,200);throw Error("simulated rollback");}
        await runtime.query("COMMIT");
        return result;
      }catch(e){await runtime.query("ROLLBACK");throw e;}
    };
    const forUser=()=>admin.query("SELECT id FROM sessions WHERE user_id=$1",[ids[0]]);
    await assert.rejects(login(db,emails[0],password,alternate),/simulated rollback/);
    assert.equal((await forUser()).rowCount,1);
    abort=false;
    assert.equal((await login(db,emails[0],password,alternate)).status,200);
    await admin.query("UPDATE rate_limit_events SET occurred_at=now()-interval '16 minutes',expires_at=now()-interval '1 minute' WHERE subject_digest=$1",[subjects[0]]);
    assert.equal((await send(emails[0],password)).status,200);
    // Isolate the maintenance SQL so it cannot delete unrelated expired rows.
    await admin.query("BEGIN");
    try {
      const cleanup=await readFile(new URL("../scripts/cleanup-rate-limit.sql",import.meta.url),"utf8");
      await admin.query("CREATE TEMP TABLE cleanup_fixture (LIKE public.rate_limit_events INCLUDING ALL) ON COMMIT DROP");
      await admin.query("INSERT INTO cleanup_fixture SELECT * FROM public.rate_limit_events WHERE subject_digest=ANY($1::bytea[])",[[subjects[0],subjects[3]]]);
      assert.equal((await admin.query(cleanup.replaceAll("public.rate_limit_events","cleanup_fixture"))).rowCount,10);
      assert.equal((await admin.query("SELECT id FROM cleanup_fixture")).rowCount,1);
    } finally { await admin.query("ROLLBACK"); }
  } finally {
    try {
      if(server){server.kill();await stopped;}
      await admin.query("DELETE FROM users WHERE id=ANY($1::uuid[])",[ids]);
      await admin.query("DELETE FROM rate_limit_events WHERE subject_digest=ANY($1::bytea[])",[[...subjects,alternate]]);
      assert.equal((await admin.query("SELECT id FROM sessions WHERE user_id=ANY($1::uuid[])",[ids])).rowCount,0);
    } finally {await runtime.end();await admin.end();}
  }
});
