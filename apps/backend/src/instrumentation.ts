export async function register() {
  if (process.env.NEXT_RUNTIME === "nodejs") {
    if (process.env.NEXT_PHASE === "phase-production-build") return;
    const { startWorker } = await import("./modules/account/reconciliation-worker");
    await startWorker();
  }
}