import { privateApi,invalid } from "../../../../../shared/http/private-api";
import { detail } from "../../../../../modules/finance/read-transactions";
import { changeTransaction } from "../../../../../modules/finance/change-finance";
import { transactionId } from "../../../../../modules/finance/create-input";

type Context={params:Promise<{id:string}>};
async function transaction(request:Request,ctx:Context){
  const {id}=await ctx.params;
  const write=request.method!=="GET";
  return privateApi(request,write,(tx,owner)=>{
    const parsed=transactionId.safeParse(id);
    if(!parsed.success)invalid();
    return write?changeTransaction(tx,owner,request,parsed.data):detail(tx,owner.id,parsed.data);
  });
}
export const GET=transaction;
export const PATCH=transaction;
export const DELETE=transaction;
