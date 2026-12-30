import {privateApi} from "../../../../shared/http/private-api";

export function GET(req:Request){
  return privateApi(req,false,async (_tx,{id,email,timezone,created_at})=>({
    data:{id,email,timezone,created_at,email_verified:true}
  }));
}
