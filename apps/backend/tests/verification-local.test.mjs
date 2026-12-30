import assert from "node:assert/strict";
import test from "node:test";
import { randomBytes, randomUUID } from "node:crypto";
import { spawn } from "node:child_process";
import { once } from "node:events";
import { join } from "node:path";
import { mkdir, readdir, readFile, unlink, rmdir, mkdtemp } from "node:fs/promises";
import { setTimeout as delay } from "node:timers/promises";
import pg from "pg";
import argon2 from "argon2";
import { verificationSubjects } from "../src/modules/auth/verification.ts";
import { loginSubject } from "../src/modules/auth/login.ts";

function localUrl(name, role) {
  const url = new URL(process.env[name]);
  assert.ok(url.protocol==="postgresql:" && url.hostname==="localhost" && url.port==="5432" &&
    url.pathname==="/arthamuda_dev" && url.username===role && !url.search && !url.hash, "Target uji salah");
  return url.href;
}

test("registration activates account and reset OTP only goes to registered email",async () => {
  const admin = new pg.Client({connectionString:localUrl("MIGRATION_URL","postgres")});
  const runtime = new pg.Client({connectionString:localUrl("DATABASE_URL","arthamuda_dev_user")});
  const config = { source:"127.0.0.1",limiterKey:randomBytes(32),codeKey:Buffer.from(process.env.VERIFICATION_CODE_KEY,"hex") };
  const emails = Array.from({length:3},()=>randomUUID()+"@example.invalid");
  const [email, foreign, second] = emails;
  const subject = address=>verificationSubjects(config,address).issue;
  const source = verificationSubjects(config,email).source;
  const password=randomBytes(20).toString("hex");
  const newPassword=randomBytes(20).toString("hex");
  const parent=join(process.env.LOCALAPPDATA,"ArthaMuda");
  const folder=await mkdtemp(join(parent,"qa-mail-"));
  const mailbox=join(folder,"ArthaMuda","verification-mail");
  await mkdir(mailbox,{recursive:true});
  const base="http://127.0.0.1:49333/api/v1";
  let server, stopped;
  await admin.connect();
  try {
    await runtime.connect();
    const env={...process.env,LOCALAPPDATA:folder,LOGIN_LIMITER_KEY:config.limiterKey.toString("hex"),NEXT_TELEMETRY_DISABLED:"1"};
    for(const key of ["MIGRATION_URL","PGPASSWORD","PGUSER"]) delete env[key];
    server=spawn(process.execPath,["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p","49333"],
      {env,windowsHide:true,stdio:["ignore","pipe","pipe"]});
    stopped=once(server,"exit"); let ready=false;
    server.stdout.on("data",chunk=>{if(/Ready in/i.test(chunk.toString()))ready=true;});server.stderr.resume();
    for(let n=0;n<150&&!ready&&server.exitCode===null;n++)await delay(100);
    assert.ok(ready,"Server belum siap");
    async function request(path,input,opts={}) {
      const r=await fetch(base+"/auth/"+path,{method:"POST",headers:{"content-type":"application/json"},
        body:JSON.stringify(input),...opts});
      const body=await r.json();
      assert.ok(body.meta.request_id);
      assert.equal(r.headers.get("x-request-id"),body.meta.request_id);
      if(r.status===429)assert.ok(Number(r.headers.get("retry-after"))>0);
      return {status:r.status,body};
    }
    const reg=(address,override={})=>request("register",{email:address,password,timezone:"Asia/Jakarta",...override});
    const row=async(sql,args)=>(await admin.query(sql,args)).rows[0];
    async function receiveReset(address) {
      for(let n=0;n<100;n++){
        for(const file of await readdir(mailbox)){
          if(!file.endsWith(".eml"))continue;
          const message=await readFile(join(mailbox,file),"utf8");
          if(!message.includes("To: "+address+"\r\n"))continue;
          assert.ok(message.includes("Subject: Reset password ArthaMuda"));
          const match=/Kode reset Anda: (\d{6})\r\n/.exec(message);
          assert.ok(match,"Format email reset salah");return match[1];
        }
        await delay(30);
      }
      throw Error("Email reset uji tidak diterima");
    }
    const before=await row("SELECT md5(string_agg(to_jsonb(c)::text,'' ORDER BY id)) AS hash FROM categories c");
    assert.equal((await reg(email,{password:"short"})).status,422);
    assert.equal((await reg(email,{password:"1234567"})).status,422);
    assert.equal((await reg(email,{timezone:"No/Such_Zone"})).status,422);
    assert.equal((await reg(email,{unknown:true})).status,422);
    assert.equal((await request("register",{}, {body:"{"})).status,400);
    assert.equal((await request("register",{}, {body:"x".repeat(16385)})).status,413);
    assert.equal((await request("register",{}, {headers:{"content-type":"text/plain"}})).status,415);

    const registered=await reg(" "+email.toUpperCase()+" ");
    assert.equal(registered.status,202);
    assert.deepEqual(registered.body.data,{message:"Pendaftaran diterima."});
    const account=await row("SELECT id,email,password_hash,timezone,email_verified_at FROM users WHERE email=$1",[email]);
    assert.equal(account.email,email);
    assert.ok(account.email_verified_at instanceof Date);
    assert.ok(account.password_hash.startsWith("$argon2id$") && await argon2.verify(account.password_hash,password));
    assert.equal(account.timezone,"Asia/Jakarta");
    assert.equal((await row("SELECT count(*)::int AS n FROM email_verification_challenges WHERE user_id=$1",[account.id])).n,0);
    await delay(150);
    assert.equal((await readdir(mailbox)).length,0);
    const signed=await request("login",{email,password});
    assert.equal(signed.status,200);
    assert.equal(signed.body.data.user.email_verified,true);
    assert.equal(signed.body.data.user.timezone,"Asia/Jakarta");
    const response=await fetch(base+"/categories",{headers:{authorization:"Bearer "+signed.body.data.session_token}});
    assert.equal(response.status,200);
    const actual=(await response.json()).data.sort((a,b)=>a.id.localeCompare(b.id));
    assert.equal(actual.length,63);
    assert.deepEqual(actual,(await admin.query("SELECT id,parent_id,name,icon_key FROM categories ORDER BY id")).rows);

    await admin.query("UPDATE rate_limit_events SET occurred_at=occurred_at-interval '61 seconds',expires_at=expires_at-interval '61 seconds' WHERE subject_digest=$1",[subject(email)]);
    assert.equal((await reg(email,{password:"changed-password",timezone:"UTC"})).status,202);
    const unchanged=await row("SELECT password_hash,timezone FROM users WHERE id=$1",[account.id]);
    assert.ok(await argon2.verify(unchanged.password_hash,password));
    assert.equal(unchanged.timezone,"Asia/Jakarta");
    assert.equal((await request("login",{email,password})).status,200);

    const unknown=await request("password-reset/request",{email:foreign});
    assert.equal(unknown.status,202);
    await delay(150);
    assert.equal((await readdir(mailbox)).length,0);
    const started=await request("password-reset/request",{email});
    assert.equal(started.status,202);
    assert.deepEqual(started.body.data,unknown.body.data);
    const code=await receiveReset(email);
    const verified=await request("password-reset/verify",{email,code});
    assert.equal(verified.status,200);
    assert.equal(verified.body.data.expires_in_seconds,600);
    const completed=await request("password-reset/complete",{
      reset_token:verified.body.data.reset_token,new_password:newPassword,
    });
    assert.equal(completed.status,200);
    assert.deepEqual(completed.body.data,{password_reset:true});
    assert.equal((await request("login",{email,password})).status,401);
    const newLogin=await request("login",{email,password:newPassword});
    assert.equal(newLogin.status,200);
    assert.equal((await row("SELECT count(*)::int AS n FROM sessions WHERE user_id=$1 AND revoked_at IS NOT NULL",[account.id])).n,2);
    assert.equal((await reg(second,{password:"12345678"})).status,202);
    assert.equal((await request("login",{email:second,password:"12345678"})).status,200);
    assert.equal((await row("SELECT count(*)::int AS n FROM users WHERE email=$1",[foreign])).n,0);
    assert.deepEqual(await row("SELECT md5(string_agg(to_jsonb(c)::text,'' ORDER BY id)) AS hash FROM categories c"),before);
  } finally {
    try {
      if(server){server.kill();await stopped;}
      await admin.query("DELETE FROM users WHERE email=ANY($1::text[])",[emails]);
      const digests=[source,...emails.flatMap(address=>[
        subject(address),verificationSubjects(config,address,"password_reset").issue,
        loginSubject(address,config.source,config.limiterKey)])];
      await admin.query("DELETE FROM rate_limit_events WHERE subject_digest=ANY($1::bytea[])",[digests]);
      for(const file of await readdir(mailbox))await unlink(join(mailbox,file));
      await rmdir(mailbox);await rmdir(join(folder,"ArthaMuda"));await rmdir(folder);
    } finally {await runtime.end();await admin.end();}
  }
});
