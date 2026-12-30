import { createHash,createHmac,timingSafeEqual } from "node:crypto";
import { z } from "zod";
import { Prisma } from "../../generated/prisma/client";
import { ApiError,invalid,type Tx,type Owner } from "../../shared/http/private-api";

type Category = {id:string;name:string;icon_key:string;is_archived:boolean};
export type Item = {id:string;type:string;amount_idr:string;category_id:string;subcategory_id:string|null;
  category:Category;subcategory:Category|null;note:string|null;transaction_date:string;transaction_time:string;
  created_at:string;updated_at:string};
type Row = Item & {version:string};

const columns = Prisma.sql`SELECT t.id,t.type,t.amount_idr::text,t.category_id,t.subcategory_id,t.note,t.version::text,
    to_char(t.transaction_date,'YYYY-MM-DD') transaction_date,to_char(t.transaction_time,'HH24:MI:SS') transaction_time,
    to_char(t.created_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') created_at,
    to_char(t.updated_at AT TIME ZONE 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US"Z"') updated_at,
    jsonb_build_object('id',c.id,'name',c.name,'icon_key',c.icon_key,'is_archived',c.archived_at IS NOT NULL) category,
    CASE WHEN s.id IS NOT NULL THEN jsonb_build_object('id',s.id,'name',s.name,'icon_key',s.icon_key,'is_archived',s.archived_at IS NOT NULL) END subcategory
  FROM public.transactions t JOIN public.categories c ON c.id=t.category_id LEFT JOIN public.categories s ON s.id=t.subcategory_id`;
const ordering=Prisma.sql`ORDER BY t.transaction_date DESC,t.transaction_time DESC,t.created_at DESC,t.id DESC`;
function item({version:_,...rest}:Row):Item { return rest; }
export async function recent(tx:Tx,user:string) {
  return (await tx.$queryRaw<Row[]>(Prisma.sql`${columns} WHERE t.user_id=${user}::uuid ${ordering} LIMIT 5`)).map(item);
}
export async function detail(tx:Tx,user:string,id:string) {
  const [row]=await tx.$queryRaw<Row[]>(Prisma.sql`${columns} WHERE t.user_id=${user}::uuid AND t.id=${id}::uuid`);
  if(!row)throw new ApiError(404,"NOT_FOUND","Transaksi tidak ditemukan.");
  const data=item(row);
  const hash=createHash("sha256").update(JSON.stringify([row.version,data])).digest("base64url");
  return {data,etag:'"tx1-'+hash+'"'};
}
const filters=z.strictObject({type:z.enum(["all","income","expense"]).default("all"),
  range:z.enum(["7d","30d","12w","6m"]).default("7d"),limit:z.string().regex(/^[1-9]\d{0,2}$/).default("20")
    .transform(Number).refine(n=>n<=100),cursor:z.string().optional()});
const cursorData=z.strictObject({v:z.literal(1),kid:z.literal("local1"),user:z.uuid(),type:z.string(),range:z.string(),
  limit:z.number(),from:z.iso.date(),to:z.iso.date(),exp:z.number(),pos:z.tuple([z.iso.date(),z.string(),z.string(),z.uuid()])});
function secret() {
  const key=process.env.HISTORY_CURSOR_KEY;
  if(!key || !/^[0-9a-f]{64}$/.test(key))throw new ApiError(503,"SERVICE_UNAVAILABLE","Kunci cursor belum tersedia.");
  return Buffer.from(key,"hex");
}
function signature(value:string){return createHmac("sha256",secret()).update(value).digest("base64url");}
function badCursor():never { throw new ApiError(400,"INVALID_CURSOR","Cursor tidak sesuai."); }
function decode(raw:string) {
  const [body,mac,...extra]=raw.split(".");
  if(!body||!mac||extra.length||!/^[A-Za-z0-9_-]{43}$/.test(mac)||!timingSafeEqual(Buffer.from(mac),Buffer.from(signature(body))))badCursor();
  try {return cursorData.parse(JSON.parse(Buffer.from(body,"base64url").toString()));}
  catch {return badCursor();}
}
export async function history(tx:Tx,owner:Owner,request:Request) {
  const params=new URL(request.url).searchParams;
  const parsed=filters.safeParse(Object.fromEntries(params));
  if(!parsed.success || [...params.keys()].some(k=>params.getAll(k).length!==1))invalid();
  const {type,range,limit,cursor}=parsed.data;
  const state=cursor===undefined?undefined:decode(cursor);
  if(state && (state.user!==owner.id||state.range!==range||state.type!==type||state.limit!==limit))badCursor();
  if(state && state.exp<=Date.now())throw new ApiError(400,"CURSOR_EXPIRED","Cursor kedaluwarsa.");
  const end=new Date(owner.today+"T00:00:00Z");
  if(range==="6m"){end.setUTCDate(1);end.setUTCMonth(end.getUTCMonth()-5);}
  else end.setUTCDate(end.getUTCDate()-({ "7d":6,"30d":29,"12w":83 }[range]));
  const from=state?.from??end.toISOString().slice(0,10),to=state?.to??owner.today;
  const pos=state?.pos;
  const rows=await tx.$queryRaw<Row[]>(Prisma.sql`${columns} WHERE t.user_id=${owner.id}::uuid
    AND t.transaction_date BETWEEN ${from}::date AND ${to}::date
    ${type==="all"?Prisma.empty:Prisma.sql`AND t.type=${type}`}
    ${pos?Prisma.sql`AND (t.transaction_date,t.transaction_time,t.created_at,t.id) <
      (${pos[0]}::date,${pos[1]}::time,${pos[2]}::timestamptz,${pos[3]}::uuid)`:Prisma.empty}
    ${ordering} LIMIT ${limit+1}`);
  const more=rows.length>limit;
  const data=rows.slice(0,limit).map(item);
  let next:string|null=null;
  if(more){
    const last=data[data.length-1];
    const body=Buffer.from(JSON.stringify({v:1,kid:"local1",user:owner.id,type,range,limit,from,to,
      exp:state?.exp??Date.now()+1800000,pos:[last.transaction_date,last.transaction_time,last.created_at,last.id]})).toString("base64url");
    next=body+"."+signature(body);
  }
  return {data,meta:{period:{from,to,timezone:owner.timezone},pagination:{next_cursor:next,has_more:more}}};
}
