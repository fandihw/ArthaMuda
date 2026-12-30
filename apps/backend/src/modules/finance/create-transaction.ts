import { randomUUID } from "node:crypto";
import type { Prisma, PrismaClient } from "../../generated/prisma/client";
import { createFingerprint, type CreateInput } from "./create-input.ts";

type Result = { status: 200 | 201; data: unknown } | { status: 401 | 409 | 422; code: string };
type Category = { id: string; parent_id: string | null; name: string; icon_key: string };
function summary({ id, name, icon_key }: Category) { return { id, name, icon_key, is_archived: false }; }

async function verifiedOwner(db: Pick<PrismaClient, "$queryRaw">, digest: Buffer) {
  const [user] = await db.$queryRaw<{id: string; today: string}[]>`
    SELECT u.id, to_char(statement_timestamp() AT TIME ZONE u.timezone,'YYYY-MM-DD') AS today
    FROM public.sessions s JOIN public.users u ON u.id=s.user_id
    WHERE s.token_hash=${digest} AND s.revoked_at IS NULL AND s.issued_at<=statement_timestamp()
      AND s.expires_at>statement_timestamp() AND u.email_verified_at IS NOT NULL`;
  return user;
}

async function persist(tx: Prisma.TransactionClient, owner: string, session: Buffer, key: string,
  input: CreateInput, fingerprint: Buffer): Promise<Result> {
  await tx.$executeRaw`SET LOCAL lock_timeout = '2s'`;
  await tx.$queryRaw`SELECT id FROM public.users WHERE id=${owner}::uuid FOR UPDATE`;
  const user = await verifiedOwner(tx,session);
  if (user?.id !== owner) return { status: 401, code: "INVALID_SESSION" };
  const [prior] = await tx.$queryRaw<{fingerprint_version: string; request_digest: Uint8Array; resource_id: string; changed: boolean}[]>`
    SELECT fingerprint_version,request_digest,resource_id,changed FROM public.idempotency_records
    WHERE user_id=${owner}::uuid AND operation='create_transaction' AND key=${key}::uuid`;
  if (prior) {
    if (prior.fingerprint_version !== "idem1") throw new Error("Unknown fingerprint version");
    if (!fingerprint.equals(prior.request_digest)) return { status: 409, code: "IDEMPOTENCY_KEY_REUSED" };
    return { status: 200, data: { replayed: true, operation: "create_transaction",
      resource_id: prior.resource_id, changed: prior.changed } };
  }

  if (input.transaction_date > user.today) return { status: 422, code: "VALIDATION_ERROR" };
  const categories = await tx.$queryRaw<Category[]>`
    SELECT id,parent_id,name,icon_key FROM public.categories WHERE archived_at IS NULL
      AND (id=${input.category_id}::uuid OR id=${input.subcategory_id}::uuid)`;
  const root = categories.find(c => c.id === input.category_id && c.parent_id === null);
  const child = categories.find(c => c.id === input.subcategory_id && c.parent_id === input.category_id);
  if (!root || (input.subcategory_id && !child)) return { status: 422, code: "VALIDATION_ERROR" };

  const id = randomUUID();
  const [times] = await tx.$queryRaw<{created_at: string; updated_at: string}[]>`
    INSERT INTO public.transactions(id,user_id,category_id,subcategory_id,type,amount_idr,transaction_date,transaction_time,note)
    VALUES (${id}::uuid,${owner}::uuid,${root.id}::uuid,${input.subcategory_id}::uuid,${input.type},
      ${input.amount_idr}::bigint,${input.transaction_date}::date,${input.transaction_time}::time,${input.note})
    RETURNING to_char(created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS created_at,
      to_char(updated_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS updated_at`;
  await tx.$executeRaw`UPDATE public.users SET balance_version=balance_version+1 WHERE id=${owner}::uuid`;
  await tx.$executeRaw`INSERT INTO public.idempotency_records
    (user_id,operation,key,fingerprint_version,request_digest,resource_id,changed)
    VALUES (${owner}::uuid,'create_transaction',${key}::uuid,'idem1',${fingerprint},${id}::uuid,true)`;
  return { status: 201, data: { id, ...input, ...times, category: summary(root), subcategory: child ? summary(child) : null } };
}

export async function createTransaction(db: PrismaClient, session: Buffer, key: string, input: CreateInput): Promise<Result> {
  const owner = await verifiedOwner(db,session);
  if (!owner) return { status: 401, code: "INVALID_SESSION" };
  const fingerprint = createFingerprint(input);
  for (let attempt = 0; ; attempt++) {
    try {
      return await db.$transaction(tx => persist(tx,owner.id,session,key,input,fingerprint),
        { isolationLevel: "ReadCommitted", timeout: 5000, maxWait: 2000 });
    } catch (error) {
      const e = error as { code?: string; meta?: { code?: string; driverAdapterError?: { cause?: { originalCode?: string } } } };
      const sqlState = e.meta?.driverAdapterError?.cause?.originalCode ?? e.meta?.code;
      if (sqlState === "55P03") return { status: 409, code: "OPERATION_IN_PROGRESS" };
      if (e.code !== "P2034" && sqlState !== "40001" && sqlState !== "40P01") throw error;
      if (attempt >= 2) return { status: 409, code: "OPERATION_IN_PROGRESS" };
    }
  }
}
