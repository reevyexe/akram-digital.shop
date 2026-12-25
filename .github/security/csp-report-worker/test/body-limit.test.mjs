import test from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

test("streamed bodies above 32 KiB are rejected without a content-length header", async () => {
  const body = new ReadableStream({
    start(controller) {
      controller.enqueue(new Uint8Array(33 * 1024));
      controller.close();
    },
  });
  const request = new Request("https://worker.example/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/csp-report" },
    body,
    duplex: "half",
  });
  const response = await worker.fetch(request);
  assert.equal(response.status, 413);
});
