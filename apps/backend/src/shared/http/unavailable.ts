const transientCodes = new Set([
  "P1001", "P1002", "P1008", "P1017", "P2024", "ECONNREFUSED", "ECONNRESET",
  "ETIMEDOUT", "EPIPE", "53300", "57P01", "57P02", "57P03",
]);

export function unavailable(error: unknown): boolean {
  if (!error || typeof error !== "object") return false;
  const e = error as {
    code?: string;
    meta?: { code?: string; driverAdapterError?: { cause?: { kind?: string; originalCode?: string } } };
  };
  const cause = e.meta?.driverAdapterError?.cause;
  return [e.code, e.meta?.code, cause?.originalCode].some(
    (code) => typeof code === "string" && (transientCodes.has(code) || /^08[0-9A-Z]{3}$/.test(code)),
  ) || cause?.kind === "DatabaseNotReachable" || cause?.kind === "ConnectionClosed" || cause?.kind === "SocketTimeout";
}
