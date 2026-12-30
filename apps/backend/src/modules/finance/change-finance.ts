import { createHash,randomUUID } from "node:crypto";
import { z } from "zod";
import { ApiError,invalid,jsonInput,type Tx,type Owner,type Reply } from "../../shared/http/private-api";
import { balance } from "../reports/financial-summary";
import { detail } from "./read-transactions";
import { createInput,transactionId } from "./create-input";

const adjustForm=z.strictObject({target_balance_idr:z.string().regex(/^(0|-?[1-9]\d{0,11})$/),
  expected_version:z.string().regex(/^(0|[1-9]\d*)$/)});
const patchForm=createInput.partial().refine(v=>Object.keys(v).length>0);
type Prior={request_digest:Uint8Array;fingerprint_version:string;resource_id:string|null;changed:boolean};
type Action="adjust_balance"|"update_transaction"|"delete_transaction";

async function once(tx:Tx,owner:Owner,request:Request,action:Action,id:string|null,body:unknown,
  run:(match:string|null)=>Promise<{reply:Reply;resource:string|null;changed:boolean}>):Promise<Reply> {
  const key=request.headers.get("Idempotency-Key");
  if(!key)throw new ApiError(400,key===null?"IDEMPOTENCY_KEY_MISSING":"IDEMPOTENCY_KEY_INVALID","Kunci aksi wajib valid.");
  if(!transactionId.safeParse(key).success)throw new ApiError(400,"IDEMPOTENCY_KEY_INVALID","Kunci aksi tidak valid.");
  const match=id?request.headers.get("If-Match"):null;
  if(id&&!match)throw new ApiError(428,"PRECONDITION_REQUIRED","Sertakan ETag terakhir.");
  const canonicalBody=body===null?null:Object.fromEntries(Object.entries(body as object).sort(([a],[b])=>a<b?-1:a>b?1:0));
  const hash=createHash("sha256").update(JSON.stringify({body:canonicalBody,format:"idem1",if_match:match,operation:action,resource_id:id})).digest();
  const op=id?action+":"+id:action;
  const [prior]=await tx.$queryRaw<Prior[]>`SELECT fingerprint_version,request_digest,resource_id,changed FROM public.idempotency_records
    WHERE user_id=${owner.id}::uuid AND operation=${op} AND key=${key}::uuid`;
  if(prior){
    if(prior.fingerprint_version!=="idem1")throw new Error("Unknown fingerprint version");
    if(!hash.equals(prior.request_digest))throw new ApiError(409,"IDEMPOTENCY_KEY_REUSED","Kunci aksi telah digunakan.");
    return {data:{replayed:true,operation:action,resource_id:prior.resource_id,changed:prior.changed}};
  }
  const {reply,resource,changed}=await run(match);
  await tx.$executeRaw`INSERT INTO public.idempotency_records(user_id,operation,key,fingerprint_version,request_digest,resource_id,changed)
    VALUES(${owner.id}::uuid,${op},${key}::uuid,'idem1',${hash},${resource}::uuid,${changed})`;
  return reply;
}
async function bump(tx:Tx,id:string){
  await tx.$executeRaw`UPDATE public.users SET balance_version=balance_version+1 WHERE id=${id}::uuid`;
}
export async function adjust(tx:Tx,owner:Owner,req:Request) {
  const parsed=adjustForm.safeParse(await jsonInput(req));
  if(!parsed.success)invalid();
  const input=parsed.data;
  return once(tx,owner,req,"adjust_balance",null,input,async()=>{
    const before=await balance(tx,owner.id);
    if(input.expected_version!==before.balance_version)throw new ApiError(409,"BALANCE_VERSION_CONFLICT","Periksa kembali saldo.",
      {current_balance_idr:before.balance_idr,current_version:before.balance_version});
    const delta=BigInt(input.target_balance_idr)-BigInt(before.balance_idr);
    const id=delta===0n?null:randomUUID();
    if(id){
      await tx.$executeRaw`INSERT INTO public.balance_adjustments(id,user_id,balance_before_idr,delta_idr,balance_after_idr,idempotency_key)
        VALUES(${id}::uuid,${owner.id}::uuid,${before.balance_idr}::numeric,${delta.toString()}::numeric,
          ${input.target_balance_idr}::numeric,${req.headers.get("Idempotency-Key")}::uuid)`;
      await bump(tx,owner.id);
    }
    return {resource:id,changed:id!==null,reply:{status:id?201:200,data:{changed:id!==null,adjustment_id:id,
      balance_before_idr:before.balance_idr,delta_idr:delta.toString(),balance_after_idr:input.target_balance_idr,
      balance_version:(BigInt(before.balance_version)+(id?1n:0n)).toString()}}};
  });
}
export async function changeTransaction(tx:Tx,owner:Owner,req:Request,id:string) {
  const remove=req.method==="DELETE";
  const raw=remove?null:await jsonInput(req);
  const parsed=remove?null:patchForm.safeParse(raw);
  if(parsed&&!parsed.success)invalid();
  // Zod defaults for create must not turn omitted PATCH fields into explicit nulls.
  if(!remove && Object.keys(raw as object).length===0)invalid();
  const patch=parsed?.success?Object.fromEntries(Object.keys(raw as object).map(k=>[k,Reflect.get(parsed.data,k)])):null;
  return once(tx,owner,req,remove?"delete_transaction":"update_transaction",id,patch,async match=>{
    const old=await detail(tx,owner.id,id);
    if(old.etag!==match)throw new ApiError(412,"PRECONDITION_FAILED","Transaksi telah berubah.");
    if(remove){
      await tx.$executeRaw`DELETE FROM public.transactions WHERE id=${id}::uuid AND user_id=${owner.id}::uuid`;
      await bump(tx,owner.id);
      return {reply:{status:204},resource:id,changed:true};
    }
    const data=old.data;
    if(patch?.category_id && patch.category_id!==data.category_id && !("subcategory_id" in patch))invalid();
    const next={...data,...patch};
    if(next.transaction_date>owner.today)invalid();
    if(next.category_id!==data.category_id || next.subcategory_id!==data.subcategory_id){
      const [allowed]=await tx.$queryRaw<{ok:boolean}[]>`SELECT EXISTS(SELECT 1 FROM public.categories c
        WHERE c.id=${next.category_id}::uuid AND c.parent_id IS NULL AND c.archived_at IS NULL
        AND (${next.subcategory_id}::uuid IS NULL OR EXISTS(SELECT 1 FROM public.categories s WHERE
        s.id=${next.subcategory_id}::uuid AND s.parent_id=c.id AND s.archived_at IS NULL))) ok`;
      if(!allowed.ok)invalid();
    }
    const changed=Object.entries(patch??{}).some(([k,v])=>Reflect.get(data,k)!==v);
    if(changed){
      await tx.$executeRaw`UPDATE public.transactions SET type=${next.type},amount_idr=${next.amount_idr}::bigint,
        category_id=${next.category_id}::uuid,subcategory_id=${next.subcategory_id}::uuid,
        transaction_date=${next.transaction_date}::date,transaction_time=${next.transaction_time}::time,
        note=${next.note},version=version+1,updated_at=statement_timestamp() WHERE id=${id}::uuid AND user_id=${owner.id}::uuid`;
      await bump(tx,owner.id);
    }
    return {reply:{data:(await detail(tx,owner.id,id)).data},resource:id,changed};
  });
}
