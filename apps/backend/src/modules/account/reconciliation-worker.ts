export async function startWorker(){
  const {getDatabase}=await import("../../infrastructure/database/client");
  const {reconcilePending}=await import("./reconcile");
  async function tick(){
    try {await reconcilePending(getDatabase());}
    catch {console.error("Account deletion reconciliation incomplete. Retrying.");}
    finally {setTimeout(tick,60_000).unref();}
  }
  setTimeout(tick,60_000).unref();
}
