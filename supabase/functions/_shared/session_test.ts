import { sessionIdFromValidatedJwt } from "./session.ts";

const validSessionId = "00000000-0000-4000-8000-000000000201";

function makeToken(payload: unknown): string {
  const encoded = btoa(JSON.stringify(payload)).replace(/=/g, "").replace(/\+/g, "-").replace(/\//g, "_");
  return `header.${encoded}.signature`;
}

Deno.test("extracts a UUID session_id from a validated JWT payload", () => {
  if (sessionIdFromValidatedJwt(makeToken({ session_id: validSessionId })) !== validSessionId) {
    throw new Error("Expected the session UUID to be extracted.");
  }
});

Deno.test("rejects a missing session_id", () => {
  if (sessionIdFromValidatedJwt(makeToken({ sub: validSessionId })) !== null) {
    throw new Error("A token without session_id must be rejected.");
  }
});

Deno.test("rejects a malformed session_id", () => {
  if (sessionIdFromValidatedJwt(makeToken({ session_id: "not-a-uuid" })) !== null) {
    throw new Error("A malformed session_id must be rejected.");
  }
});

Deno.test("rejects malformed JWT structures", () => {
  for (const token of ["", "one.two", "one..three", "one.two.three.four"]) {
    if (sessionIdFromValidatedJwt(token) !== null) {
      throw new Error("Malformed JWT structure must be rejected.");
    }
  }
});

Deno.test("rejects invalid base64url JSON payloads", () => {
  if (sessionIdFromValidatedJwt("header.e30-invalid.signature") !== null) {
    throw new Error("Invalid JWT payload must be rejected.");
  }
});
