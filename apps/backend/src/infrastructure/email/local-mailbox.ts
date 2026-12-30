import { constants } from "node:fs";
import { access, mkdir, rename, unlink, writeFile } from "node:fs/promises";
import { join } from "node:path";
import { randomUUID } from "node:crypto";

export interface VerificationMail {
  ready(): Promise<void>;
  send(email: string, code: string, purpose?: "registration" | "password_reset"): Promise<void>;
}

export function localMailbox(directory: string): VerificationMail {
  return {
    async ready() {
      await mkdir(directory, { recursive: true, mode: 0o700 });
      await access(directory, constants.W_OK);
    },
    async send(email, code, purpose = "registration") {
      const base = join(directory, randomUUID());
      const content = [
        "From: ArthaMuda <verification@arthamuda.invalid>", "To: "+email,
        "Date: "+new Date().toUTCString(), purpose==="password_reset"?"Subject: Reset password ArthaMuda":"Subject: Kode verifikasi ArthaMuda",
        "MIME-Version: 1.0", "Content-Type: text/plain; charset=utf-8", "",
        (purpose==="password_reset"?"Kode reset Anda: ":"Kode verifikasi Anda: ")+code, "Kode berlaku selama 10 menit.", "",
      ].join("\r\n");
      await writeFile(base+".tmp", content, { flag: "wx", mode: 0o600 });
      try { await rename(base+".tmp", base+".eml"); }
      catch (error) { await unlink(base+".tmp"); throw error; }
    },
  };
}
