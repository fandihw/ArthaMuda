import assert from "node:assert/strict";
import test from "node:test";
import { loginResponse } from "../src/modules/auth/login-response.ts";

for (const [fault, status] of [[Error("secret-detail"),500],[{code:"P1001"},503]]) {
  test("login repository failure " + status, async () => {
    const req = new Request("http://localhost/", {method:"POST",headers:{"Content-Type":"application/json"},
      body: JSON.stringify({email:"example@example.invalid",password:"test-value"})});
    const response = await loginResponse(req, async () => { throw fault; });
    const body = await response.json();
    assert.equal(response.status,status);
    assert.equal(body.error.code,status === 500 ? "INTERNAL_ERROR" : "SERVICE_UNAVAILABLE");
    assert.equal(body.meta.request_id,response.headers.get("x-request-id"));
    assert.match(response.headers.get("cache-control"),/no-store/);
    assert.doesNotMatch(JSON.stringify(body),/secret-detail|session_token|P1001|test-value/);
  });
}
