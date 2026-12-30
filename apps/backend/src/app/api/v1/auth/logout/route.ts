import {privateApi} from "../../../../../shared/http/private-api";

export function POST(req:Request){
  return privateApi(req,true,async(tx,owner,digest)=>{
    await tx.$executeRaw`UPDATE public.sessions SET revoked_at=statement_timestamp()
      WHERE user_id=${owner.id}::uuid AND token_hash=${digest}`;
    return {status:204};
  });
}
