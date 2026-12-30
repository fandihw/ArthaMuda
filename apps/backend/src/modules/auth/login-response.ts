import { z } from "zod";
import { authJson } from "../../shared/http/auth-json.ts";
import type { login } from "./login";

const form = z.strictObject({ email: z.string().trim().toLowerCase().pipe(z.email()), password: z.string() });

export function loginResponse(request: Request,
  authenticate: (email: string, password: string) => ReturnType<typeof login>) {
  return authJson(request, form, input => authenticate(input.email, input.password));
}
