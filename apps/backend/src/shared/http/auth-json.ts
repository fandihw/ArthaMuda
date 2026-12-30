import { randomUUID } from "node:crypto";
import type { ZodType } from "zod";
import { unavailable } from "./unavailable.ts";

import { readJson } from "./read-json.ts";
const errors = {
  400: ["BAD_REQUEST", "Body JSON tidak dapat dibaca."],
  401: ["INVALID_CREDENTIALS", "Email atau password salah."],
  403: ["EMAIL_NOT_VERIFIED", "Email belum terverifikasi."],
  413: ["PAYLOAD_TOO_LARGE", "Body terlalu besar."],
  415: ["UNSUPPORTED_MEDIA_TYPE", "Gunakan application/json."],
  422: ["VALIDATION_ERROR", "Periksa kembali data yang diisi."],
  429: ["RATE_LIMITED", "Batas permintaan tercapai."],
  500: ["INTERNAL_ERROR", "Terjadi kesalahan internal."],
  503: ["SERVICE_UNAVAILABLE", "Layanan sementara tidak tersedia."],
};

type Result = { status: 200 | 202; data: unknown } | { status: 401 | 403 | 503 }
  | { status: 422; code: "VERIFICATION_CODE_INVALID" | "RESET_TOKEN_INVALID" } | { status: 429; retryAfter: number };

export async function authJson<T>(request: Request, schema: ZodType<T>,
  execute: (input: T) => Promise<Result>) {
  const meta = { request_id: randomUUID() };
  const headers = new Headers({ "X-Request-ID": meta.request_id, "Cache-Control": "private, no-store" });
  function fail(status: keyof typeof errors) {
    const [code, message] = errors[status];
    return Response.json({ error: { code, message }, meta }, { status, headers });
  }
  try {
    const parsed = await readJson(request);
    if ('status' in parsed) return fail(parsed.status);
    const { body } = parsed;
    const input = schema.safeParse(body);
    if (!input.success) return fail(422);
    const result = await execute(input.data);
    if ("data" in result) return Response.json({ data: result.data, meta }, { status: result.status, headers });
    if (result.status === 422) return Response.json({
      error: { code: result.code, message: result.code==="RESET_TOKEN_INVALID"?"Otorisasi reset tidak berlaku.":"Kode tidak valid atau sudah tidak berlaku." }, meta,
    }, { status: 422, headers });
    if (result.status === 429) headers.set("Retry-After", String(result.retryAfter));
    return fail(result.status);
  } catch (error) {
    return fail(unavailable(error) ? 503 : 500);
  }
}
