import { randomUUID } from "node:crypto";
import type { CategoryItem } from "./category-repository";

import { unavailable } from "../../shared/http/unavailable.ts";

export async function categoriesResponse(
  request: Request,
  authenticate: (authorization: string | null) => Promise<boolean>,
  list: () => Promise<CategoryItem[]>,
) {
  const requestId = randomUUID();
  const meta = { request_id: requestId };
  const headers = { "X-Request-ID": requestId, "Cache-Control": "private, no-store" };
  function failure(status: number, code: string, message: string) {
    return Response.json({ error: { code, message }, meta }, { status, headers });
  }

  try {
    if (!(await authenticate(request.headers.get("authorization")))) {
      return failure(401, "INVALID_SESSION", "Sesi tidak valid atau telah berakhir.");
    }
    return Response.json({ data: await list(), meta }, { headers });
  } catch (error) {
    if (unavailable(error)) return failure(503, "SERVICE_UNAVAILABLE", "Layanan sementara tidak tersedia.");
    return failure(500, "INTERNAL_ERROR", "Terjadi kesalahan internal.");
  }
}
