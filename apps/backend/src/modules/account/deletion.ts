import * as argon2 from "argon2";
import { z } from "zod";
import { ApiError, invalid, jsonInput, privateApi } from "../../shared/http/private-api";
import { getDatabase } from "../../infrastructure/database/client";
import { markerStore } from "./marker-store";
import { erase } from "./reconcile";

const schema=z.strictObject({password:z.string(),confirmation:z.literal("DELETE_ACCOUNT")});
export function deleteAccount(request:Request) {
  return privateApi(request,true,async(tx,{id})=>{
    const input=schema.safeParse(await jsonInput(request));
    if(!input.success) return invalid();
    const user=await tx.user.findUniqueOrThrow({where:{id},select:{passwordHash:true}});
    if(!await argon2.verify(user.passwordHash,input.data.password))
      throw new ApiError(403,"REAUTHENTICATION_FAILED","Password saat ini salah.");
    const authorizedAt=new Date().toISOString();
    await tx.$executeRaw`INSERT INTO public.account_deletion_checks(user_id) VALUES (${id}::uuid) ON CONFLICT DO NOTHING`;
    return async()=>{
      try {
        await (await markerStore()).create(id,authorizedAt);
        await erase(getDatabase(),id);
      } catch {throw new ApiError(503,"SERVICE_UNAVAILABLE","Hasil penghapusan belum dapat dipastikan.");}
      return {status:204};
    };
  },503);
}
