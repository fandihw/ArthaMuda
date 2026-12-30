import { privateApi } from "../../../../../shared/http/private-api";
import { adjust } from "../../../../../modules/finance/change-finance";

export const dynamic = "force-dynamic";
export function POST(request: Request) {
  return privateApi(request,true,(tx,owner)=>adjust(tx,owner,request));
}
