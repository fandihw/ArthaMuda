import type { PrismaClient } from "../../generated/prisma/client";
import { markerStore } from "./marker-store.ts";

// One committed DELETE cascades all private rows. Reapplying an authenticated UUID is safe.
export async function erase(db:PrismaClient,id:string) {
  await db.$executeRaw`DELETE FROM public.users WHERE id=${id}::uuid`;
}

export async function reconcileAccount(db:PrismaClient,id:string) {
  if(!await (await markerStore()).confirmed(id)) return false;
  await erase(db,id);
  return true;
}

export async function reconcilePending(db:PrismaClient) {
  let cursor:string|null=null;
  let unavailable=false;
  for (;;) {
    const page:{user_id:string}[]=await db.$queryRaw`
      SELECT user_id FROM public.account_deletion_checks WHERE ${cursor}::uuid IS NULL OR user_id>${cursor}::uuid
      ORDER BY user_id LIMIT 100`;
    for(const {user_id} of page) {
      try {await reconcileAccount(db,user_id);} catch {unavailable=true;}
      cursor=user_id;
    }
    if(page.length<100) break;
  }
  if(unavailable) throw Error("Deletion reconciliation incomplete");
}
