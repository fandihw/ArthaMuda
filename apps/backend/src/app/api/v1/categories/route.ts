import { getDatabase } from "../../../../infrastructure/database/client";
import { hasVerifiedSession } from "../../../../modules/auth/session-repository";
import { listActiveCategories } from "../../../../modules/finance/category-repository";
import { categoriesResponse } from "../../../../modules/finance/categories-response";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export function GET(request: Request) {
  return categoriesResponse(
    request,
    (authorization) => hasVerifiedSession(authorization, getDatabase),
    () => listActiveCategories(getDatabase()),
  );
}
