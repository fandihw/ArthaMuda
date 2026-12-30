import { createHash, createHmac, randomBytes, randomUUID } from "node:crypto";
import * as argon2 from "argon2";
import type { PrismaClient } from "../../generated/prisma/client";

type Query = Pick<PrismaClient, "$queryRaw" | "$executeRaw">;
type User = { id: string; email: string; password_hash: string; email_verified_at: Date | null; timezone: string };
type Denial = { status: 401 | 403 } | { status: 429; retryAfter: number };
type Success = { status: 200; data: { session_token: string; token_type: "Bearer"; expires_at: string;
  user: { id: string; email: string; timezone: string; email_verified: true } } };

let dummyHash: Promise<string> | undefined;

export function loginSubject(email: string, source: string, key: Buffer) {
  return createHmac("sha256", key).update(JSON.stringify(["login_failure", email, source])).digest();
}

async function retryAfter(db: Query, digest: Buffer) {
  const [window] = await db.$queryRaw<{ seconds: number }[]>`
    SELECT CASE WHEN count(*) >= 10 THEN
      greatest(1, ceil(extract(epoch FROM min(expires_at) - statement_timestamp()))::int)
      ELSE 0 END AS seconds FROM public.rate_limit_events
    WHERE rule = 'login_failure' AND subject_digest = ${digest}
      AND occurred_at > statement_timestamp() - interval '15 minutes'
  `;
  return window.seconds;
}

function findAccount(db: Query, email: string) {
  return db.$queryRaw<User[]>`
    SELECT id,email,password_hash,email_verified_at,timezone FROM public.users WHERE email = ${email}
  `;
}

export async function login(db: PrismaClient, email: string, password: string, digest: Buffer): Promise<Denial | Success> {
  const wait = await retryAfter(db, digest);
  if (wait) return { status: 429, retryAfter: wait };
  const [account] = await findAccount(db, email);
  const hash = account?.password_hash ?? await (dummyHash ??= argon2.hash(randomBytes(32), {
    type: argon2.argon2id, memoryCost: 19456, timeCost: 2, parallelism: 1,
  }));
  const matches = await argon2.verify(hash, password);

  return db.$transaction(async (tx): Promise<Denial | Success> => {
    // Separate statements give the recount a fresh READ COMMITTED snapshot after the lock.
    await tx.$queryRaw`SELECT 1 FROM pg_advisory_xact_lock(${digest.readBigInt64BE()}::bigint)`;
    const remaining = await retryAfter(tx, digest);
    if (remaining) return { status: 429, retryAfter: remaining };
    if (!account || !matches) {
      await tx.$executeRaw`INSERT INTO public.rate_limit_events
        (id,rule,subject_digest,occurred_at,expires_at)
        VALUES (${randomUUID()}::uuid,'login_failure',${digest},statement_timestamp(),
                statement_timestamp()+interval '15 minutes')`;
      return { status: 401 };
    }
    await tx.$queryRaw`SELECT id FROM public.users WHERE id=${account.id}::uuid FOR UPDATE`;
    const [current] = await findAccount(tx, email);
    if (current?.id !== account.id || current.password_hash !== hash) return { status: 401 };
    if (!current.email_verified_at) return { status: 403 };
    const token = randomBytes(32).toString("base64url");
    const tokenHash = createHash("sha256").update(token).digest();
    const [session] = await tx.$queryRaw<{ expires_ms: bigint }[]>`
      INSERT INTO public.sessions (id,user_id,token_hash,issued_at,expires_at)
      SELECT ${randomUUID()}::uuid,id,${tokenHash},statement_timestamp(),statement_timestamp()+interval '168 hours'
      FROM public.users WHERE id=${current.id}::uuid AND email=${email}
        AND password_hash=${hash} AND email_verified_at IS NOT NULL
      RETURNING floor(extract(epoch FROM expires_at) * 1000)::bigint AS expires_ms
    `;
    if (!session) return { status: 401 };
    return { status: 200, data: { session_token: token, token_type: "Bearer",
      expires_at: new Date(Number(session.expires_ms)).toISOString(), user: { id: current.id, email: current.email,
        email_verified: true, timezone: current.timezone } } };
  }, { isolationLevel: "ReadCommitted" });
}
