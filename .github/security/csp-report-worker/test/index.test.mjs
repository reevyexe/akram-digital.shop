import test from "node:test";
import assert from "node:assert/strict";
import worker from "../src/index.js";

const invoke = (path, init = {}) =>
  worker.fetch(new Request(`https://worker.example${path}`, init));

test("health endpoint returns 200 without exposing configuration", async () => {
  const response = await invoke("/health");
  assert.equal(response.status, 200);
  assert.equal(await response.text(), "ok");
});

test("unknown paths return 404", async () => {
  const response = await invoke("/");
  assert.equal(response.status, 404);
});

test("report endpoint rejects methods other than POST", async () => {
  const response = await invoke("/__csp-reports", { method: "GET" });
  assert.equal(response.status, 405);
  assert.equal(response.headers.get("allow"), "POST");
});

test("report endpoint rejects unsupported content types", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "text/plain" },
    body: "{}",
  });
  assert.equal(response.status, 415);
});

test("legacy CSP report is accepted and discarded", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/csp-report" },
    body: JSON.stringify({ "csp-report": { "document-uri": "https://example.test/" } }),
  });
  assert.equal(response.status, 204);
  assert.equal(await response.text(), "");
  assert.equal(response.headers.get("cache-control"), "no-store");
});

test("Reporting API array is accepted and discarded", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/reports+json" },
    body: JSON.stringify([{ type: "csp-violation", body: { blockedURL: "https://cdn.example" } }]),
  });
  assert.equal(response.status, 204);
});

test("Reporting API rejects non-CSP report types and array bodies", async () => {
  const wrongType = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/reports+json" },
    body: JSON.stringify([{ type: "deprecation", body: { id: "test" } }]),
  });
  assert.equal(wrongType.status, 400);

  const arrayBody = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/reports+json" },
    body: JSON.stringify([{ type: "csp-violation", body: [] }]),
  });
  assert.equal(arrayBody.status, 400);
});

test("malformed JSON is rejected", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/csp-report" },
    body: "{",
  });
  assert.equal(response.status, 400);
});

test("invalid report shapes are rejected", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/csp-report" },
    body: JSON.stringify({ unexpected: true }),
  });
  assert.equal(response.status, 400);
});

test("declared oversized bodies are rejected before parsing", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: {
      "content-type": "application/csp-report",
      "content-length": "40000",
    },
    body: "{}",
  });
  assert.equal(response.status, 413);
});

test("response headers prevent caching and MIME sniffing", async () => {
  const response = await invoke("/__csp-reports", {
    method: "POST",
    headers: { "content-type": "application/csp-report" },
    body: JSON.stringify({ "csp-report": {} }),
  });
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.equal(response.headers.get("x-content-type-options"), "nosniff");
});
