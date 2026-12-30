import { localVerification } from "../../../../../../modules/auth/local-verification";

export const runtime = "nodejs";

export function POST(request: Request) {
  return localVerification(request, "request");
}
