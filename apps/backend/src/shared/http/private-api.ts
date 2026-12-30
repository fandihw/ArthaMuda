import { randomUUID } from "node:crypto";
import type { Prisma } from "../../generated/prisma/client";
import { getDatabase } from "../../infrastructure/database/client";
import { sessionDigest } from "../../modules/auth/session-repository";
import { readJson } from "./read-json";
import { unavailable } from "./unavailable";

export type Tx = Prisma.TransactionClient;
export type Owner = { id:string; email:string; timezone:string; today:string; created_at:string; as_of:string };
export type Reply = { data?:unknown; status?:number; meta?:Record<string,unknown>; etag?:string };
export class ApiError extends Error {
  constructor(readonly status:number, readonly code:string, message:string, readonly details?:unknown) { super(message); }
}
export function invalid(message = "Periksa kembali data yang diisi."): never {
  throw new ApiError(422,"VALIDATION_ERROR",message);
}
export async function jsonInput(request:Request) {
  const result = await readJson(request);
  if ("body" in result) return result.body;
  throw new ApiError(result.status, {400:"BAD_REQUEST",413:"PAYLOAD_TOO_LARGE",415:"UNSUPPORTED_MEDIA_TYPE"}[result.status],
    "Body JSON tidak dapat diterima.");
}

async function current(tx:Tx, digest:Buffer) {
  const [owner] = await tx.$queryRaw<Owner[]>`
    SELECT u.id,u.email,u.timezone,to_char(statement_timestamp() AT TIME ZONE u.timezone,'YYYY-MM-DD') AS today,
      to_char(u.created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS created_at,
      to_char(transaction_timestamp() AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') AS as_of
    FROM public.sessions s JOIN public.users u ON u.id=s.user_id
    WHERE s.token_hash=${digest} AND s.revoked_at IS NULL AND s.issued_at<=statement_timestamp()
      AND s.expires_at>statement_timestamp() AND u.email_verified_at IS NOT NULL`;
  if (!owner) throw new ApiError(401,"INVALID_SESSION","Sesi tidak valid atau telah berakhir.");
  return owner;
}

export async function privateApi(request:Request, write:boolean, work:(tx:Tx,owner:Owner,digest:Buffer)=>Promise<Reply | (()=>Promise<Reply>)>, lockConflictStatus:409|503=409) {
  const id = randomUUID();
  const headers = new Headers({"X-Request-ID":id,"Cache-Control":"private, no-store, no-transform"});
  try {
    const digest = sessionDigest(request.headers.get("authorization"));
    if (!digest) throw new ApiError(401,"INVALID_SESSION","Sesi tidak valid atau telah berakhir.");
    const authorized = await getDatabase().$transaction(async tx=>{
      let owner = await current(tx,digest);
      if (write) {
        await tx.$executeRaw`SET LOCAL lock_timeout='2s'`;
        await tx.$queryRaw`SELECT id FROM public.users WHERE id=${owner.id}::uuid FOR UPDATE`;
        owner = await current(tx,digest);
      }
      return work(tx,owner,digest);
    }, {isolationLevel:write?"ReadCommitted":"RepeatableRead",timeout:5000,maxWait:2000});
    const result = typeof authorized==='function' ? await authorized() : authorized;
    if (result.status===204) return new Response(null,{status:204,headers});
    if (result.etag) {
      headers.set("ETag",result.etag); headers.set("Content-Encoding","identity");
      return Response.json({data:result.data},{headers});
    }
    return Response.json({data:result.data,meta:{...result.meta,request_id:id}},{headers,status:result.status??200});
  } catch(error) {
    const db = error as { meta?:{code?:string;driverAdapterError?:{cause?:{originalCode?:string}}} };
    const state = db?.meta?.driverAdapterError?.cause?.originalCode ?? db?.meta?.code;
    const failure = error instanceof ApiError ? error : state==="55P03" && lockConflictStatus===503 ? new ApiError(503,"SERVICE_UNAVAILABLE","Layanan sementara tidak tersedia.") : state==="55P03" ?
      new ApiError(409,"OPERATION_IN_PROGRESS","Ulangi dengan kunci dan input semula.") : unavailable(error) ?
      new ApiError(503,"SERVICE_UNAVAILABLE","Layanan sementara tidak tersedia.") :
      new ApiError(500,"INTERNAL_ERROR","Terjadi kesalahan internal.");
    if(failure.code==="OPERATION_IN_PROGRESS")headers.set("Retry-After","1");
    return Response.json({error:{code:failure.code,message:failure.message,details:failure.details},meta:{request_id:id}},
      {status:failure.status,headers});
  }
}
