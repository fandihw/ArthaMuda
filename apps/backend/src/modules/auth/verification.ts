import { createHash, randomBytes, createHmac, randomInt, randomUUID, timingSafeEqual } from "node:crypto";
import * as argon2 from "argon2";
import type { PrismaClient, Prisma } from "../../generated/prisma/client";

type Tx = Prisma.TransactionClient;
export type VerificationConfig = { limiterKey: Buffer; codeKey: Buffer; source: string };
type Registration = { password: string; timezone: string };
type Issued = { status: 202; delivery?: { email: string; code: string } } | { status: 429; retryAfter: number };
type Purpose = "registration" | "password_reset";

function digest(key: Buffer, ...values: string[]) {
  return createHmac("sha256", key).update(JSON.stringify(values)).digest();
}
export function verificationSubjects(config: VerificationConfig, email: string, purpose: Purpose = "registration") {
  return { source: digest(config.limiterKey, "verification_source", config.source),
    issue: digest(config.limiterKey, "verification_issue", purpose, email) };
}
export function codeDigest(key: Buffer, id: string, user: string, email: string, code: string, purpose: Purpose = "registration") {
  return digest(key, purpose, id, user, email, code);
}
async function lock(tx: Tx, subject: Buffer) {
  await tx.$queryRaw`SELECT 1 FROM pg_advisory_xact_lock(${subject.readBigInt64BE()}::bigint)`;
}
type Rule = "verification_source" | "verification_issue";
async function waitTime(tx: Tx, rule: Rule, subject: Buffer) {
  const [row] = await tx.$queryRaw<{seconds: number}[]>`
    SELECT greatest(0,
      CASE WHEN count(*) >= ${rule === "verification_source" ? 20 : 5}
        THEN ceil(extract(epoch FROM min(expires_at) - statement_timestamp()))::int ELSE 0 END,
      CASE WHEN ${rule === "verification_issue"} THEN
        ceil(extract(epoch FROM max(occurred_at) + interval '60 seconds' - statement_timestamp()))::int ELSE 0 END
    ) AS seconds FROM public.rate_limit_events
    WHERE rule=${rule} AND subject_digest=${subject} AND occurred_at > statement_timestamp()-interval '1 hour'
  `;
  return row.seconds;
}
async function record(tx: Tx, rule: Rule, subject: Buffer) {
  await tx.$executeRaw`INSERT INTO public.rate_limit_events(id,rule,subject_digest,occurred_at,expires_at)
    VALUES (${randomUUID()}::uuid,${rule},${subject},statement_timestamp(),statement_timestamp()+interval '1 hour')`;
}

export async function registerAccount(db: PrismaClient, config: VerificationConfig, email: string,
  password: string, timezone: string): Promise<Issued> {
  const subjects = verificationSubjects(config, email, "registration");
  const sourceWait = await waitTime(db, "verification_source", subjects.source);
  if (sourceWait) return { status: 429, retryAfter: sourceWait };
  const passwordHash = await argon2.hash(password, {
    type: argon2.argon2id, memoryCost: 19456, timeCost: 2, parallelism: 1,
  });
  return db.$transaction(async (tx): Promise<Issued> => {
    await lock(tx, subjects.source);
    const sourceDelay = await waitTime(tx, "verification_source", subjects.source);
    if (sourceDelay) return { status: 429, retryAfter: sourceDelay };
    await record(tx, "verification_source", subjects.source);
    await lock(tx, subjects.issue);
    const emailDelay = await waitTime(tx, "verification_issue", subjects.issue);
    if (emailDelay) return { status: 429, retryAfter: emailDelay };
    await record(tx, "verification_issue", subjects.issue);
    await tx.$executeRaw`INSERT INTO public.users(id,email,password_hash,timezone)
      VALUES (${randomUUID()}::uuid,${email},${passwordHash},${timezone})
      ON CONFLICT (email) DO NOTHING`;
    await tx.$executeRaw`UPDATE public.users SET email_verified_at=statement_timestamp(),updated_at=statement_timestamp()
      WHERE email=${email} AND email_verified_at IS NULL`;
    return { status: 202 };
  }, { isolationLevel: "ReadCommitted" });
}

export async function issueCode(db: PrismaClient, config: VerificationConfig, email: string,
  registration?: Registration, purpose: Purpose = "registration"): Promise<Issued> {
  const subjects = verificationSubjects(config, email, purpose);
  // Avoid an expensive password hash for a source that already exhausted its budget.
  const sourceWait = await waitTime(db, "verification_source", subjects.source);
  if (sourceWait) return { status: 429, retryAfter: sourceWait };
  const passwordHash = registration && await argon2.hash(registration.password, {
    type: argon2.argon2id, memoryCost: 19456, timeCost: 2, parallelism: 1,
  });
  return db.$transaction(async (tx): Promise<Issued> => {
    await lock(tx, subjects.source);
    const sourceDelay = await waitTime(tx, "verification_source", subjects.source);
    if (sourceDelay) return { status: 429, retryAfter: sourceDelay };
    await record(tx, "verification_source", subjects.source);
    await lock(tx, subjects.issue);
    const emailDelay = await waitTime(tx, "verification_issue", subjects.issue);
    if (emailDelay) return { status: 429, retryAfter: emailDelay };
    // Reserve the public quota even for ineligible recipients to prevent account enumeration.
    await record(tx, "verification_issue", subjects.issue);
    if (registration && passwordHash) {
      await tx.$executeRaw`INSERT INTO public.users(id,email,password_hash,timezone)
        VALUES (${randomUUID()}::uuid,${email},${passwordHash},${registration.timezone})
        ON CONFLICT (email) DO NOTHING`;
    }
    const [user] = await tx.$queryRaw<{id: string}[]>`
      SELECT id FROM public.users WHERE email=${email} AND (email_verified_at IS NULL)=${purpose==="registration"}`;
    if (!user) return { status: 202 };
    const previous = await tx.$queryRaw<{id: string; code_digest: Buffer}[]>`
      UPDATE public.email_verification_challenges SET invalidated_at=statement_timestamp()
      WHERE user_id=${user.id}::uuid AND purpose=${purpose} AND invalidated_at IS NULL AND consumed_at IS NULL
      RETURNING id,code_digest`;
    const id = randomUUID();
    let code: string;
    do { code = randomInt(1_000_000).toString().padStart(6,"0"); }
    while (previous.some(old => timingSafeEqual(old.code_digest, codeDigest(config.codeKey,old.id,user.id,email,code,purpose))));
    const hash = codeDigest(config.codeKey,id,user.id,email,code,purpose);
    await tx.$executeRaw`INSERT INTO public.email_verification_challenges
      (id,user_id,email,purpose,code_digest,sent_at,expires_at)
      VALUES (${id}::uuid,${user.id}::uuid,${email},${purpose},${hash},
        statement_timestamp(),statement_timestamp()+interval '10 minutes')`;
    return { status: 202, delivery: { email, code } };
  }, { isolationLevel: "ReadCommitted" });
}

export async function verifyCode(db: PrismaClient, config: VerificationConfig, email: string, code: string, purpose: Purpose = "registration") {
  return db.$transaction(async tx => {
    await lock(tx, verificationSubjects(config,email,purpose).issue);
    const [challenge] = await tx.$queryRaw<{id: string; user_id: string; code_digest: Buffer}[]>`
      SELECT c.id,c.user_id,c.code_digest FROM public.email_verification_challenges c
      JOIN public.users u ON u.id=c.user_id WHERE u.email=${email} AND c.email=u.email
        AND c.purpose=${purpose} AND (u.email_verified_at IS NULL)=${purpose==="registration"}
        AND c.consumed_at IS NULL AND c.invalidated_at IS NULL
        AND c.expires_at > statement_timestamp() AND c.attempt_count < 5
      ORDER BY c.sent_at DESC LIMIT 1`;
    if (!challenge) return false;
    if (!timingSafeEqual(challenge.code_digest, codeDigest(config.codeKey,challenge.id,challenge.user_id,email,code,purpose))) {
      await tx.$executeRaw`UPDATE public.email_verification_challenges SET attempt_count=attempt_count+1,
        invalidated_at=CASE WHEN attempt_count=4 THEN statement_timestamp() ELSE NULL END
        WHERE id=${challenge.id}::uuid`;
      return false;
    }
    const changed = await tx.$executeRaw`UPDATE public.email_verification_challenges SET consumed_at=statement_timestamp()
      WHERE id=${challenge.id}::uuid AND expires_at > statement_timestamp()`;
    if (!changed) return false;
    if (purpose==="password_reset") {
      const token=randomBytes(32).toString("base64url");
      const hash=createHash("sha256").update(token).digest();
      await tx.$executeRaw`INSERT INTO public.password_reset_authorizations(id,user_id,challenge_id,token_hash,expires_at)
        VALUES (${randomUUID()}::uuid,${challenge.user_id}::uuid,${challenge.id}::uuid,${hash},statement_timestamp()+interval '10 minutes')`;
      return token;
    }
    await tx.$executeRaw`UPDATE public.users SET email_verified_at=statement_timestamp(),updated_at=statement_timestamp()
      WHERE id=${challenge.user_id}::uuid`;
    return true;
  }, { isolationLevel: "ReadCommitted" });
}

export async function completeReset(db:PrismaClient,config:VerificationConfig,token:string,password:string) {
  if(!/^[a-zA-Z0-9_-]{43}$/.test(token))return false;
  const hash=createHash("sha256").update(token).digest();
  const [grant]=await db.$queryRaw<{id:string;user_id:string;email:string}[]>`
    SELECT g.id,g.user_id,u.email FROM public.password_reset_authorizations g JOIN public.users u ON u.id=g.user_id
    WHERE g.token_hash=${hash} AND g.used_at IS NULL AND g.expires_at>statement_timestamp() AND u.email_verified_at IS NOT NULL`;
  if(!grant)return false;
  const passwordHash=await argon2.hash(password,{type:argon2.argon2id,memoryCost:19456,timeCost:2,parallelism:1});
  return db.$transaction(async tx=>{
    await lock(tx,verificationSubjects(config,grant.email,"password_reset").issue);
    await tx.$queryRaw`SELECT id FROM public.users WHERE id=${grant.user_id}::uuid FOR UPDATE`;
    const consumed=await tx.$executeRaw`UPDATE public.password_reset_authorizations SET used_at=statement_timestamp()
      WHERE id=${grant.id}::uuid AND used_at IS NULL AND expires_at>statement_timestamp()`;
    if(!consumed)return false;
    await tx.$executeRaw`UPDATE public.users SET password_hash=${passwordHash},updated_at=statement_timestamp() WHERE id=${grant.user_id}::uuid`;
    await tx.$executeRaw`UPDATE public.sessions SET revoked_at=statement_timestamp() WHERE user_id=${grant.user_id}::uuid AND revoked_at IS NULL`;
    await tx.$executeRaw`UPDATE public.password_reset_authorizations SET used_at=statement_timestamp()
      WHERE user_id=${grant.user_id}::uuid AND used_at IS NULL`;
    await tx.$executeRaw`UPDATE public.email_verification_challenges SET invalidated_at=statement_timestamp()
      WHERE user_id=${grant.user_id}::uuid AND purpose='password_reset' AND consumed_at IS NULL AND invalidated_at IS NULL`;
    return true;
  });
}