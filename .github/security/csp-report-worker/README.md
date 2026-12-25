# Reevyexe CSP report Worker (preview only)

This Worker is an isolated receiver for browser CSP violation reports. It is **not deployed** and has no route attached to `reevyexe.store`.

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

The test suite covers health and routing, both report formats, malformed input, declared and streamed size limits, and response headers.

## Preview deployment (not performed)

The included `wrangler.toml` enables a `workers.dev` preview endpoint. A future preview deployment should use the Cloudflare preview URL only. Do not create a zone route, custom-domain binding, DNS record, or production response-header rule as part of preview testing.

After an explicitly approved preview deployment, test:

- `GET /health` returns `200` and `ok`.
- Valid legacy and Reporting API reports return `204`.
- Invalid JSON returns `400`.
- Bodies above 32 KiB return `413`.
- No report contents appear in Worker logs, storage, or outbound requests.

## Future report-only integration (not enabled)

Only after preview validation and separate approval, a report-only header could reference a dedicated reporting endpoint, for example:

```http
Reporting-Endpoints: csp-endpoint="https://<approved-preview-host>/__csp-reports"
Content-Security-Policy-Report-Only: default-src 'self'; report-to csp-endpoint; report-uri https://<approved-preview-host>/__csp-reports
```

This is an illustrative placeholder, not a ready-to-apply policy. The actual CSP must be derived from a complete inventory of the shop's inline scripts/styles and third-party dependencies. Do not enforce it or copy it to production. Keep the existing production headers unchanged until the policy is tested against all public shop and Arena flows.
