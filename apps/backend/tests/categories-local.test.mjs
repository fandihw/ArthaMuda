import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createHash, randomBytes, randomUUID } from "node:crypto";
import { once } from "node:events";
import { setTimeout as delay } from "node:timers/promises";
import test from "node:test";
import pg from "pg";
import { listActiveCategories } from "../src/modules/finance/category-repository.ts";

function localUrl(variable, role) {
  const url = new URL(process.env[variable]);
  assert.ok(url.protocol === "postgresql:" && url.hostname === "localhost" &&
    url.port === "5432" && url.pathname === "/arthamuda_dev" && url.username === role &&
    !url.search && !url.hash, "Target pengujian lokal tidak sesuai");
  return url.href;
}

test("catalog endpoint with real sessions and isolated catalog fixtures", async () => {
  const admin = new pg.Client({ connectionString: localUrl("MIGRATION_URL", "postgres") });
  const runtime = localUrl("DATABASE_URL", "arthamuda_dev_user");
  await admin.connect();
  const users = [randomUUID(), randomUUID()];
  const sessionIds = [];
  const snapshot = async () => (await admin.query(
    "SELECT * FROM categories ORDER BY id")).rows;
  let server, stopped;
  try {
    const initial = await snapshot();
    assert.equal(initial.length, 63);
    // Test edge cases on the same connection as the uncommitted fixture.
    await admin.query("BEGIN");
    try {
      await admin.query("UPDATE categories SET archived_at = now()");
      const queryActive = () => listActiveCategories({
        $queryRaw: async (sql) => (await admin.query(sql.join(""))).rows,
      });
      assert.deepEqual(await queryActive(), []);
      await admin.query("UPDATE categories SET archived_at = NULL WHERE parent_id IS NOT NULL");
      assert.deepEqual(await queryActive(), []);
      const root = randomUUID();
      await admin.query("INSERT INTO categories(id,name,name_key,icon_key,color_key) VALUES ($1,'Temp','temp','test','test')", [root]);
      await admin.query(`INSERT INTO categories(id,parent_id,name,name_key,icon_key,color_key)
        SELECT gen_random_uuid(), $1, 'item '||n, 'item '||n, 'test','test'
        FROM generate_series(1,125) n`, [root]);
      await admin.query(`INSERT INTO categories(id,parent_id,name,name_key,icon_key,color_key,archived_at)
        VALUES (gen_random_uuid(),$1,'Hidden','hidden','test','test',now())`, [root]);
      const visible = await queryActive();
      assert.equal(visible[0].id, root);
      assert.equal(visible.length, 126);
      assert.ok(visible.slice(1).every(row => row.parent_id === root && row.name !== "Hidden"));
    } finally {
      await admin.query("ROLLBACK");
    }
    const expected = (await admin.query(`
      SELECT id,parent_id,name,icon_key FROM categories ORDER BY name,id`)).rows;
    const roots = expected.filter(row => row.parent_id === null);
    assert.equal(roots.length, 11);
    const ordered = roots.flatMap(root => [root, ...expected.filter(row => row.parent_id === root.id)]);
    assert.equal(ordered.filter(row => row.name === "Pendidikan").length, 2);

    for (const [index, id] of users.entries()) {
      await admin.query(`INSERT INTO users(id,email,password_hash,timezone,email_verified_at)
        VALUES ($1,$2,'disabled-fixture','Asia/Jakarta',$3)`, [id, id+"@example.invalid", index ? null : new Date()]);
    }
    async function session(user, ageDays, revoked) {
      const token = randomBytes(32).toString("base64url");
      const digest = createHash("sha256").update(token).digest();
      const id = randomUUID();
      sessionIds.push(id);
      await admin.query(`INSERT INTO sessions(id,user_id,token_hash,issued_at,expires_at,revoked_at)
        VALUES ($1,$2,$3,now()-$4::int*interval '24 hours',
        now()-$4::int*interval '24 hours'+interval '168 hours',$5)`,
        [id,user,digest,ageDays,revoked ? new Date() : null]);
      return "Bearer "+token;
    }
    const valid = await session(users[0], 1, false);
    const invalid = [null, "Basic invalid", "Bearer short", "Bearer "+randomBytes(32).toString("base64url"),
      await session(users[0],8,false), await session(users[0],1,true), await session(users[1],1,false)];
    const env = { ...process.env, DATABASE_URL: runtime, NEXT_TELEMETRY_DISABLED: "1" };
    for (const key of ["MIGRATION_URL","PGPASSWORD","PGUSER","LOCAL_DB_CHECK"]) delete env[key];
    server = spawn(process.execPath, ["node_modules/next/dist/bin/next","start","-H","127.0.0.1","-p","49331"],
      { env, windowsHide: true, stdio: ["ignore","pipe","pipe"] });
    stopped = once(server,"exit");
    let ready = false;
    server.stdout.on("data", chunk => { if (/Ready in/i.test(chunk.toString())) ready = true; });
    server.stderr.resume();
    for (let n=0; n<150 && !ready && server.exitCode === null; n++) await delay(100);
    assert.ok(ready, "Server lokal gagal siap");
    async function request(authorization, status) {
      const headers = authorization ? { Authorization: authorization } : {};
      const response = await fetch("http://127.0.0.1:49331/api/v1/categories",{headers});
      assert.equal(response.status, status);
      const body = await response.json();
      assert.ok(body.meta.request_id);
      assert.equal(response.headers.get("x-request-id"), body.meta.request_id);
      assert.match(response.headers.get("cache-control"), /no-store/);
      return body;
    }
    assert.deepEqual((await request(valid,200)).data, ordered);
    for (const header of invalid) {
      const body = await request(header,401);
      assert.equal(body.error.code,"INVALID_SESSION");
      assert.equal(body.data,undefined);
    }
    assert.deepEqual((await request(valid,200)).data, ordered);
    assert.deepEqual(await snapshot(),initial);
  } finally {
    try {
      if (server) { server.kill(); await stopped; }
      await admin.query("DELETE FROM users WHERE id = ANY($1::uuid[])",[users]);
      for (const [table, ids] of [["users",users],["sessions",sessionIds]]) {
        assert.equal((await admin.query("SELECT id FROM "+table+" WHERE id = ANY($1::uuid[])",[ids])).rowCount,0);
      }
    } finally {
      await admin.end();
    }
  }
});
