const limit = 16 * 1024;

export async function readJson(request: Request): Promise<{ body: unknown } | { status: 400 | 413 | 415 }> {
  if (request.headers.get("content-type")?.split(";")[0].trim().toLowerCase() !== "application/json") return { status: 415 };
  if (Number(request.headers.get("content-length")) > limit) return { status: 413 };
  const reader = request.body?.getReader();
  if (!reader) return { status: 400 };
  const chunks: Uint8Array[] = [];
  let size = 0;
  let body: unknown;
  try {
    for (;;) {
      const { value, done } = await reader.read();
      if (done) break;
      size += value.byteLength;
      if (size > limit) { await reader.cancel(); return { status: 413 }; }
      chunks.push(value);
    }
    body = JSON.parse(new TextDecoder("utf-8", { fatal: true }).decode(Buffer.concat(chunks)));
  } catch { return { status: 400 }; }
  finally { reader.releaseLock(); }
  return { body };
}
