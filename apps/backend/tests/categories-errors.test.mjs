import assert from "node:assert/strict";
import test from "node:test";
import { categoriesResponse } from "../src/modules/finance/categories-response.ts";

for (const [fault, status, code] of [
  [new Error("private backend detail"), 500, "INTERNAL_ERROR"],
  [{ code: "P2010", meta: { code: "08006" } }, 503, "SERVICE_UNAVAILABLE"],
  [{ code: "P1001" }, 503, "SERVICE_UNAVAILABLE"],
]) {
  test(`repository failure returns ${status} ${code}`, async () => {
    const response = await categoriesResponse(new Request("http://localhost/"), async () => true,
      async () => { throw fault; });
    assert.equal(response.status, status);
    const body = await response.json();
    assert.equal(body.error.code, code);
    assert.equal(response.headers.get("x-request-id"), body.meta.request_id);
    assert.ok(body.meta.request_id);
    assert.match(response.headers.get("cache-control"), /no-store/);
    assert.deepEqual(Object.keys(body).sort(), ["error", "meta"]);
    assert.doesNotMatch(JSON.stringify(body), /private backend detail|P2010|P1001/);
  });
}
