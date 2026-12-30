import { getDatabase } from "../../../../../infrastructure/database/client";
import { login, loginSubject } from "../../../../../modules/auth/login";
import { loginResponse } from "../../../../../modules/auth/login-response";

export const runtime = "nodejs";

export function POST(request: Request) {
  return loginResponse(request, (email, password) => {
    const key = process.env.LOGIN_LIMITER_KEY;
    if (process.env.LOGIN_SOURCE_MODE !== "loopback" || !key || !/^[a-f0-9]{64}$/.test(key)) {
      throw new Error("Konfigurasi limiter lokal belum tersedia");
    }
    const digest = loginSubject(email, "127.0.0.1", Buffer.from(key, "hex"));
    return login(getDatabase(), email, password, digest);
  });
}
