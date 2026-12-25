# Reevyexe CSP source inventory — report-only planning

Audit scope: all 25 repository HTML documents, including the public shop, owner console and Arena routes.

## Findings

- Inline scripts are present across 22 HTML documents.
- Inline styles are present across 16 HTML documents.
- Inline event handlers are present on the homepage and owner console.
- The homepage loads same-origin storefront scripts and styles, Google Fonts, Google AdSense and Supabase-related client dependencies.
- Other public pages use a mixture of same-origin assets, Google Fonts, jsDelivr-hosted Supabase UMD, and inline scripts/styles.
- Arena and owner-console flows must be included in CSP regression testing; an allowlist derived only from the homepage is insufficient.
- Cloudflare currently has baseline response headers but no enforced Content-Security-Policy header.
- No Cloudflare Worker scripts or zone Worker routes existed at the time of the read-only inventory.

## Why no CSP is enforced yet

A strict policy such as `default-src 'self'` would block current inline scripts/styles and required third-party resources. Enabling it without first removing/refactoring inline code or authorizing reviewed hashes/nonces would break real site behavior.

The safe sequence is:

1. Deploy and test the isolated report receiver on a workers.dev preview URL.
2. Attach a **report-only** policy to a non-production test surface or an explicitly approved limited preview.
3. Exercise every public shop and Arena route on desktop/mobile, including login, registration, profile, fixtures, screenshot upload/review, owner console and contact form.
4. Review violation reports without retaining personal data or full URLs longer than needed.
5. Refactor or hash only the exact inline code that needs to remain.
6. Re-run the complete browser test suite before considering production report-only headers.
7. Do not move to enforced CSP until report-only data shows no unexplained violations and all flows pass.

## Current boundary

- The Worker source and 12-test suite are in PR #185.
- An isolated preview Worker is deployed on the account's workers.dev subdomain and has passed live endpoint tests for valid reports, invalid reports, oversized bodies and unsupported methods.
- The preview has no custom domain, production route, DNS record, resource binding, log persistence or trace persistence.
- No production CSP header or response-header rule has been changed.
