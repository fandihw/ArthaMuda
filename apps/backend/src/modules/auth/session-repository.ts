import { createHash } from "node:crypto";
import type { PrismaClient } from "../../generated/prisma/client";

export async function hasVerifiedSession(
  authorization: string | null,
  database: () => Pick<PrismaClient, "$queryRaw">,
): Promise<boolean> {
  const digest = sessionDigest(authorization);
  if (!digest) return false;
  const [result] = await database().$queryRaw<{ valid: boolean }[]>`
    SELECT EXISTS (
      SELECT 1 FROM public.sessions s
      JOIN public.users u ON u.id = s.user_id
      WHERE s.token_hash = ${digest} AND s.revoked_at IS NULL
        AND s.issued_at <= CURRENT_TIMESTAMP AND s.expires_at > CURRENT_TIMESTAMP
        AND u.email_verified_at IS NOT NULL
    ) AS valid
  `;
  return result.valid;
}

export function sessionDigest(authorization: string | null) {
  // A canonical unpadded base64url encoding of 32 bytes ends in one of 16 symbols.
  const token = /^Bearer +([A-Za-z0-9_-]{42}[AEIMQUYcgkosw048])$/i.exec(authorization ?? "")?.[1];
  if (!token || Buffer.from(token, "base64url").toString("base64url") !== token) return null;

  return createHash("sha256").update(token, "ascii").digest();
}
