# Reevyexe CSP report Worker (preview only)

This Worker is deployed as an isolated preview on the account's `workers.dev` subdomain. It has **no route or custom domain attached to `reevyexe.store`**, and no production CSP header points to it.

Preview health URL: https://reevyexe-csp-report-preview.akram-badi2002.workers.dev/health

## Privacy and behavior

- Accepts legacy `application/csp-report` and Reporting API `application/reports+json` payloads at `POST /__csp-reports`.
- Limits report bodies to 32 KiB.
- Does not log, persist, forward, or otherwise retain report contents.
- Returns `204` for valid reports, `400` for malformed reports, `413` for oversized bodies, `415` for unsupported media types, and `405` for unsupported methods.
- Exposes only a plain-text `GET /health` check.
- Does not add CORS headers or expose report data in responses.

CSP reports can contain visited URLs and resource locations. The Worker deliberately discards the payload; do not add analytics, logging, storage, or forwarding without a separate privacy review.

## Local tests

Requires Node.js 22 or later with the built-in test runner:

```sh
cd .github/security/csp-report-worker
npm test
```

The 12-case CI suite covers health and routing, both report formats, malformed input, declared and streamed size limits, and response headers.

## Preview deployment verification

Cloudflare preview deployment completed on 25 December 2026. The workers.dev subdomain is enabled; preview URLs are disabled; no custom domain, zone route, resource binding, log persistence, or trace persistence is configured.

Live browser smoke tests against the preview endpoint:
- `GET /health` returned HTTP `200` with `ok`.
- Valid legacy `application/csp-report` returned `204`.
- Valid Reporting API `application/reports+json` returned `204`.
- Malformed JSON returned `400`.
- Invalid report shape returned `400`.
- Unsupported media type returned `415`.

Oversized-body and unsupported-method behavior are covered by the passing CI tests; they have not yet been separately re-run against the deployed preview endpoint. No report contents were logged or retained by the Worker; its Cloudflare logs and traces are disabled.

## Future report-only integration (not enabled)

Only after the full dependency inventory is validated and the owner separately approves a report-only rollout, a header could reference the preview endpoint, for example:

```http
Reporting-Endpoints: csp-endpoint="https://reevyexe-csp-report-preview.akram-badi2002.workers.dev/__csp-reports"
Content-Security-Policy-Report-Only: default-src 'self'; report-to csp-endpoint; report-uri https://reevyexe-csp-report-preview.akram-badi2002.workers.dev/__csp-reports
```

This is an illustrative placeholder, not a ready-to-apply policy. The actual CSP must be derived from the complete inventory of inline scripts/styles and third-party dependencies. Do not enforce it or copy it to production. Keep existing production headers unchanged until the policy is validated against all public shop and Arena flows.
