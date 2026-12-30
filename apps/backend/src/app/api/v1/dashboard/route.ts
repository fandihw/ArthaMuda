import { privateApi } from "../../../../shared/http/private-api";
import { dashboard } from "../../../../modules/reports/financial-summary";

export const dynamic = "force-dynamic";
export function GET(request: Request) {
  return privateApi(request,false,dashboard);
}
