const REPORT_PATH = "/__csp-reports";
const MAX_BODY_BYTES = 32 * 1024;

function response(body, status, extraHeaders = {}) {
  return new Response(body, {
    status,
    headers: {
      "cache-control": "no-store",
      "x-content-type-options": "nosniff",
      ...extraHeaders,
    },
  });
}

async function readLimitedBody(request) {
  const reader = request.body?.getReader();
  if (!reader) return "";

  const chunks = [];
  let total = 0;

  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > MAX_BODY_BYTES) {
        await reader.cancel();
        throw new RangeError("Report body exceeds the configured limit.");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }
  return new TextDecoder("utf-8", { fatal: true }).decode(bytes);
}

function isSupportedReport(payload, mediaType) {
  if (mediaType === "application/csp-report") {
    return Boolean(
      payload &&
      typeof payload === "object" &&
      !Array.isArray(payload) &&
      payload["csp-report"] &&
      typeof payload["csp-report"] === "object" &&
      !Array.isArray(payload["csp-report"])
    );
  }

  if (mediaType === "application/reports+json") {
    return Array.isArray(payload) && payload.every((item) =>
      item &&
      typeof item === "object" &&
      !Array.isArray(item) &&
      item.type === "csp-violation" &&
      item.body &&
      typeof item.body === "object" &&
      !Array.isArray(item.body)
    );
  }

  return false;
}

export default {
  async fetch(request) {
    const url = new URL(request.url);

    if (url.pathname === "/health" && request.method === "GET") {
      return response("ok", 200, { "content-type": "text/plain; charset=utf-8" });
    }

    if (url.pathname !== REPORT_PATH) {
      return response("Not found", 404, { "content-type": "text/plain; charset=utf-8" });
    }

    if (request.method !== "POST") {
      return response("Method not allowed", 405, {
        allow: "POST",
        "content-type": "text/plain; charset=utf-8",
      });
    }

    const mediaType = (request.headers.get("content-type") || "")
      .split(";")[0]
      .trim()
      .toLowerCase();

    if (mediaType !== "application/csp-report" && mediaType !== "application/reports+json") {
      return response("Unsupported media type", 415, {
        "content-type": "text/plain; charset=utf-8",
      });
    }

    const declaredLength = Number(request.headers.get("content-length"));
    if (Number.isFinite(declaredLength) && declaredLength > MAX_BODY_BYTES) {
      return response("Payload too large", 413, {
        "content-type": "text/plain; charset=utf-8",
      });
    }

    let raw;
    try {
      raw = await readLimitedBody(request);
    } catch (error) {
      if (error instanceof RangeError) {
        return response("Payload too large", 413, {
          "content-type": "text/plain; charset=utf-8",
        });
      }
      return response("Invalid request body", 400, {
        "content-type": "text/plain; charset=utf-8",
      });
    }

    let payload;
    try {
      payload = JSON.parse(raw);
    } catch {
      return response("Invalid JSON", 400, {
        "content-type": "text/plain; charset=utf-8",
      });
    }

    if (!isSupportedReport(payload, mediaType)) {
      return response("Invalid CSP report format", 400, {
        "content-type": "text/plain; charset=utf-8",
      });
    }

    // Intentionally do not log, persist, forward, or otherwise retain report contents.
    return response(null, 204);
  },
};
