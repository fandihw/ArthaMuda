import { readFile } from "node:fs/promises";
import { join } from "node:path";
import { randomBytes, createCipheriv, createDecipheriv } from "node:crypto";

export async function markerStore() {
  const root = process.env.DELETION_PROFILE_DIR ?? join(process.env.LOCALAPPDATA ?? "", "ArthaMuda", "seaweedfs");
  const bucket = process.env.DELETION_BUCKET ?? "arthamuda-deletion-markers";
  if (!["arthamuda-deletion-markers", "arthamuda-deletion-markers-fixture"].includes(bucket)) throw Error("Invalid bucket");
  const profile = JSON.parse(await readFile(join(root, bucket+"-writer.json"), "utf8"));
  const key = Buffer.from(JSON.parse(await readFile(join(root,"markers.json"),"utf8")).key,"base64");
  if (profile.bucket !== bucket || profile.endpoint !== "http://127.0.0.1:8334" ||
      !/^[a-f0-9]{64}$/.test(profile.token) || key.length !== 32) throw Error("Invalid storage profile");

  async function request(method:string, id:string, body?:string) {
    if (!/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(id)) throw Error("Invalid UUID");
    return fetch(profile.endpoint+"/"+bucket+"/"+id, {method,body, redirect:"error",cache:"no-store",
      headers:{authorization:"Bearer "+profile.token}, signal:AbortSignal.timeout(100_000)});
  }
  async function confirmed(id:string) {
    const res=await request("GET",id);
    if(res.status===404) return false;
    if(res.status!==200) throw Error("Marker read unavailable");
    const b=Buffer.from(await res.text(),"base64");
    const cipher=createDecipheriv("aes-256-gcm",key,b.subarray(0,12));
    cipher.setAuthTag(b.subarray(12,28)); cipher.setAAD(Buffer.from(id));
    const payload=JSON.parse(Buffer.concat([cipher.update(b.subarray(28)),cipher.final()]).toString());
    if(payload.uuid!==id || typeof payload.authorizedAt!=="string" ||
       new Date(payload.authorizedAt).toISOString()!==payload.authorizedAt) throw Error("Invalid deletion marker");
    return true;
  }
  return {confirmed, async create(id:string, authorizedAt:string) {
    const iv=randomBytes(12), cipher=createCipheriv("aes-256-gcm",key,iv);
    cipher.setAAD(Buffer.from(id));
    const encrypted=Buffer.concat([cipher.update(JSON.stringify({uuid:id,authorizedAt})),cipher.final()]);
    const body=Buffer.concat([iv,cipher.getAuthTag(),encrypted]).toString("base64");
    // A lost response and a competing writer both require independent confirmation.
    try { await (await request("PUT",id,body)).arrayBuffer(); } catch { /* confirm below */ }
    if(!await confirmed(id)) throw Error("Marker unconfirmed");
  }};
}
