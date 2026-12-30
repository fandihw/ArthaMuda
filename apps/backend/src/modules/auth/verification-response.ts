import { z } from "zod";
import type { PrismaClient } from "../../generated/prisma/client";
import type { VerificationMail } from "../../infrastructure/email/local-mailbox.ts";
import { authJson } from "../../shared/http/auth-json.ts";
import { completeReset, issueCode, registerAccount, verifyCode, type VerificationConfig } from "./verification.ts";

const email = z.string().trim().toLowerCase().pipe(z.email());
const register = z.strictObject({
  email, password: z.string().refine(value => [...value].length >= 8),
  timezone: z.string().refine(value => {
    if (!/^[a-zA-Z][a-zA-Z0-9_+./-]*$/.test(value)) return false;
    try { new Intl.DateTimeFormat("en", { timeZone: value }); return true; }
    catch { return false; }
  }),
});
const resend = z.strictObject({ email });
const verify = z.strictObject({ email, code: z.string().regex(/^[0-9]{6}$/) });
type Context = {
  db: PrismaClient;
  config: VerificationConfig;
  mail: VerificationMail;
  afterResponse: (work: () => Promise<void>) => void;
};

export type EmailOperation = "register" | "request" | "verify" | "resetRequest" | "resetVerify" | "resetComplete";

export function verificationResponse(request: Request, operation: EmailOperation,
  context: () => Context | undefined) {
  if (operation==="register") {
    return authJson(request, register, async input => {
      const ctx = context();
      if (!ctx) return { status: 503 } as const;
      const result = await registerAccount(ctx.db, ctx.config, input.email, input.password, input.timezone);
      if (result.status === 429) return result;
      return { status: 202, data: { message: "Pendaftaran diterima." } } as const;
    });
  }
  if (operation==="resetComplete") {
    const form=z.strictObject({reset_token:z.string(),new_password:z.string().refine(v=>[...v].length>=8)});
    return authJson(request,form,async input=>{
      const ctx=context();
      if(!ctx)return {status:503};
      return await completeReset(ctx.db,ctx.config,input.reset_token,input.new_password)
        ? {status:200,data:{password_reset:true}} : {status:422,code:"RESET_TOKEN_INVALID"};
    });
  }
  const purpose=operation==="resetVerify" || operation==="resetRequest" ? "password_reset" : "registration";
  if (operation==="verify" || operation==="resetVerify") {
    return authJson(request,verify,async input=>{
      const ctx=context();
      if(!ctx)return {status:503};
      const grant=await verifyCode(ctx.db,ctx.config,input.email,input.code,purpose);
      if(!grant)return {status:422,code:"VERIFICATION_CODE_INVALID"};
      return {status:200,data:typeof grant==="string"?{reset_token:grant,expires_in_seconds:600}:{email_verified:true}};
    });
  }
  async function issue(input: { email: string; password?: string; timezone?: string }) {
    const ctx = context();
    if (!ctx) return { status: 503 } as const;
    try { await ctx.mail.ready(); } catch { return { status: 503 } as const; }
    const registration = input.password !== undefined && input.timezone !== undefined
      ? { password: input.password, timezone: input.timezone } : undefined;
    const result = await issueCode(ctx.db, ctx.config, input.email, registration, purpose);
    if (result.status === 429) return result;
    const delivery = result.delivery;
    if (delivery) ctx.afterResponse(async () => {
      try { await ctx.mail.send(delivery.email, delivery.code, purpose); }
      catch { console.error("Pengiriman email verifikasi lokal gagal."); }
    });
    return { status: 202, data: { message: "Jika alamat memenuhi syarat, periksa email untuk kode verifikasi.",
      resend_after_seconds: 60 } } as const;
  }
  return authJson(request, resend, issue);
}
