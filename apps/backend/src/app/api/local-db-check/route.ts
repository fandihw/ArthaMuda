import { getDatabase } from "../../../infrastructure/database/client";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

export async function GET() {
  if (process.env.LOCAL_DB_CHECK !== "1") {
    return new Response(null, { status: 404 });
  }

  const [row] = await getDatabase().$queryRaw<{ value: number }[]>`SELECT 1 AS value`;
  return Response.json(row, { headers: { "Cache-Control": "no-store" } });
}
