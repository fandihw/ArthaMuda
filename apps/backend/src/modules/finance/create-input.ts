import { createHash } from "node:crypto";
import { z } from "zod";

export const transactionId = z.uuidv4().transform(id => id.toLowerCase());
export const createInput = z.strictObject({
  type: z.enum(["income", "expense"]),
  amount_idr: z.string().regex(/^[1-9][0-9]{0,11}$/),
  category_id: transactionId,
  subcategory_id: transactionId.nullish().transform(id => id ?? null),
  transaction_date: z.iso.date().refine(date => !date.startsWith("0000")),
  transaction_time: z.string().regex(/^(?:[01]\d|2[0-3]):[0-5]\d:[0-5]\d$/),
  note: z.string().refine(s => [...s].length <= 500 && !/[\u0000\p{Cs}]/u.test(s))
    .nullish().transform(s => s?.trim() ? s : null),
});
export type CreateInput = z.infer<typeof createInput>;

export function createFingerprint(body: CreateInput) {
  // JCS for this fixed schema: keys in UTF-16 order, only strings and null as leaves.
  const sortedBody = Object.fromEntries(Object.entries(body).sort(([a],[b]) => a < b ? -1 : a > b ? 1 : 0));
  const canonical = JSON.stringify({ body: sortedBody, format: "idem1", if_match: null,
    operation: "create_transaction", resource_id: null });
  return createHash("sha256").update(canonical, "utf8").digest();
}
