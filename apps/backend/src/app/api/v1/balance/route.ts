import { privateApi } from "../../../../shared/http/private-api";
import { balance } from "../../../../modules/reports/financial-summary";

export const dynamic = "force-dynamic";
export function GET(request: Request) {
  return privateApi(request,false,async (tx,owner)=>({data:await balance(tx,owner.id)}));
}
