import { privateApi } from "../../../../shared/http/private-api";
import { history } from "../../../../modules/finance/read-transactions";
import { randomUUID } from "node:crypto";
import { sessionDigest } from "../../../../modules/auth/session-repository";
import { createInput, transactionId } from "../../../../modules/finance/create-input";
import { createTransaction } from "../../../../modules/finance/create-transaction";
import { getDatabase } from "../../../../infrastructure/database/client";
import { readJson } from "../../../../shared/http/read-json";
import { unavailable } from "../../../../shared/http/unavailable";

export const runtime = "nodejs";

const messages: Record<string,string> = {
  INVALID_SESSION: "Sesi tidak valid atau telah berakhir.",
  IDEMPOTENCY_KEY_MISSING: "Kunci aksi wajib disertakan.",
  IDEMPOTENCY_KEY_INVALID: "Format kunci aksi tidak valid.",
  IDEMPOTENCY_KEY_REUSED: "Kunci aksi sudah dipakai untuk input berbeda.",
  OPERATION_IN_PROGRESS: "Ulangi permintaan dengan kunci dan input semula.",
  VALIDATION_ERROR: "Periksa kembali data transaksi.",
  BAD_REQUEST: "Body JSON tidak dapat dibaca.",
  PAYLOAD_TOO_LARGE: "Body terlalu besar.",
  UNSUPPORTED_MEDIA_TYPE: "Gunakan application/json.",
  SERVICE_UNAVAILABLE: "Layanan sementara tidak tersedia.",
  INTERNAL_ERROR: "Terjadi kesalahan internal.",
};

export async function POST(request: Request) {
  const meta = { request_id: randomUUID() };
  const headers = new Headers({ "X-Request-ID": meta.request_id, "Cache-Control": "private, no-store" });
  function fail(status: number, code: string) {
    if (code === "OPERATION_IN_PROGRESS") headers.set("Retry-After","1");
    return Response.json({ error: { code, message: messages[code] }, meta }, { status, headers });
  }
  try {
    const session = sessionDigest(request.headers.get("authorization"));
    if (!session) return fail(401,"INVALID_SESSION");
    const rawKey = request.headers.get("idempotency-key");
    if (rawKey === null) return fail(400,"IDEMPOTENCY_KEY_MISSING");
    const key = transactionId.safeParse(rawKey);
    if (!key.success) return fail(400,"IDEMPOTENCY_KEY_INVALID");
    const json = await readJson(request);
    if ("status" in json) return fail(json.status,{400:"BAD_REQUEST",413:"PAYLOAD_TOO_LARGE",415:"UNSUPPORTED_MEDIA_TYPE"}[json.status]);
    const input = createInput.safeParse(json.body);
    if (!input.success) return fail(422,"VALIDATION_ERROR");
    const result = await createTransaction(getDatabase(),session,key.data,input.data);
    if ("data" in result) return Response.json({ data:result.data, meta },{ status:result.status, headers });
    return fail(result.status,result.code);
  } catch (error) {
    return unavailable(error) ? fail(503,"SERVICE_UNAVAILABLE") : fail(500,"INTERNAL_ERROR");
  }
}

export function GET(request:Request) {
  return privateApi(request,false,(tx,owner)=>history(tx,owner,request));
}
