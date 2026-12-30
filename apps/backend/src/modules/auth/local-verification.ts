import { after } from "next/server";
import { join } from "node:path";
import { getDatabase } from "../../infrastructure/database/client";
import { localMailbox } from "../../infrastructure/email/local-mailbox";
import { verificationResponse, type EmailOperation } from "./verification-response";

export function localVerification(request: Request, operation: EmailOperation) {
  return verificationResponse(request, operation, () => {
    const { LOGIN_LIMITER_KEY: limiter, VERIFICATION_CODE_KEY: code, LOCALAPPDATA: base } = process.env;
    if (process.env.LOGIN_SOURCE_MODE !== "loopback" || process.env.EMAIL_DELIVERY_MODE !== "local-eml" ||
        !base || !limiter || !code || limiter === code || !/^[a-f0-9]{64}$/.test(limiter) || !/^[a-f0-9]{64}$/.test(code)) return;
    return { db: getDatabase(), config: { source: "127.0.0.1", limiterKey: Buffer.from(limiter,"hex"), codeKey: Buffer.from(code,"hex") },
      mail: localMailbox(join(base,"ArthaMuda","verification-mail")), afterResponse: after };
  });
}
