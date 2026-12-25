# Reevyexe — Phase 2 completion ledger

Last checked: 25 December 2026.

This ledger separates repository checks, live-site checks and account-side checks. A passing source test is not treated as proof of a live deployment or third-party account setting.

## Googlebot 403 root cause — verified

Cloudflare GraphQL firewall events show the managed rule `Block AI training crawlers` (rule ID `8fcb869e55804a6d94f482a0a25aa53a`) blocked real Googlebot requests on Dec 22–24, 2026, including the homepage, sitemap and public Arena pages. The existing verified-bot custom rule subsequently recorded `skip` actions for Googlebot. HTTP request analytics after Dec 24 04:50 UTC show 44 Googlebot requests: 42 HTTP 200, zero HTTP 403, and two HTTP 404 requests for `/favicon.ico` from Googlebot-Image. The latest sitemap and robots requests from Googlebot on Dec 25 returned HTTP 200. The historical Googlebot 403 issue is resolved at the Cloudflare edge; Search Console URL Inspection is a separate outstanding verification.

## Phase 2A — SEO, metadata and sitemap

| Check | Evidence | Status |
|---|---|---|
| Nine public shop pages have title, description, canonical and expected document language | Repository source audit | Pass |
| Shop titles are unique | Repository source audit and automated CI test | Pass |
| Sitemap is valid, same-origin and duplicate-free | Repository source audit and automated CI test | Pass |
| All 17 sitemap URLs map to tracked HTML files | Repository source audit and automated CI test | Pass |
| Private Arena routes excluded from sitemap | Repository source audit and automated CI test | Pass |
| robots.txt allows crawling and points to sitemap | Repository source audit and automated CI test | Pass |
| Live robots.txt fetch | Cloudflare Browser Rendering, HTTP 200 | Pass |
| Live sitemap fetch | Cloudflare Browser Rendering, HTTP 200; 17 URLs returned | Pass |
| Live title uniqueness | 17/17 crawled sitemap pages returned unique page titles | Pass |
| HTTP/www canonical redirects | `http://reevyexe.store/` and `https://www.reevyexe.store/` both resolve to `https://reevyexe.store/` | Pass |
| Live HTTP fetch for every sitemap URL | Cloudflare Browser Rendering crawl; 17/17 completed with HTTP 200 | Pass |
| Internal link crawl | 20 URLs processed: all 17 sitemap pages plus internal aliases; external/private routes excluded; one Cloudflare email-protection fragment endpoint is a crawler artifact | Pass with documented crawler artifact |
| Arena home navigation aliases | PR #184 changes five public Arena links from relative `index.html` to `/tournament/` and adds regression coverage | Awaiting merge/deployment |
| Homepage/legal Arabic-first metadata change | PR [#184](https://github.com/reevyexe/akram-digital.shop/pull/184), all five CI workflows passed | Awaiting merge approval |
| Live homepage/legal metadata after change | Production still has the old English-first metadata because PR #184 is unmerged | Pending merge/deployment verification |
| Live privacy-policy analytics loader | Production `legal.html` still loads GA4; PR #184 removes it and adds a regression test | Pending merge/deployment |
| Actual Googlebot fetch | Cloudflare GraphQL logs: 42 HTTP 200, zero HTTP 403 among 44 requests after the verified-bot exception; two Googlebot-Image 404s were for `/favicon.ico` | Pass; Search Console URL Inspection unavailable |
| OpenAI crawler access | 11 GPTBot and 4 OAI-SearchBot requests returned HTTP 200 after the exception; three older GPTBot requests had been blocked | Pass for observed OpenAI crawlers; no ClaudeBot/DeepSeekBot requests observed in the audit window |

## Phase 2B — consent, database access and CSP

| Check | Evidence | Status |
|---|---|---|
| RLS enabled across all 42 Supabase tables | Read-only Supabase audit | Pass |
| Anonymous reads limited to intended published/public data | Anonymous-role policy tests | Pass |
| Anonymous/authenticated roles cannot write owner data | Grants and policy audit | Pass |
| Private owner tables inaccessible to anon | Role-access tests | Pass |
| Service-role secrets absent from public frontend source | Repository secret-pattern audit | Pass |
| Cloudflare verified-bot WAF exception | Enabled rule matches `cf.client.bot` and verified Search/AI bot categories; skips only managed WAF rules; no other custom request-firewall ruleset is configured | Pass; corroborated by actual Googlebot 200 responses |
| Cloudflare Bot Fight Mode | Zone Bot Management API reports `fight_mode: false` | Pass |
| Browser Integrity Check | Enabled. Firewall records attribute historical Googlebot 403s to the Managed WAF rule `Block AI training crawlers`; later Googlebot requests returned 200 | No change required |
| Leaked-password protection | User declined activation; no auth setting changed | Explicitly deferred |
| AdSense consent message published for reevyexe.store | Public debug probe returned HTTP 200 but did not establish message visibility; account and eligible-region state are not exposed | Not verified; account-side check required |
| AdSense privacy-policy URL set to legal.html | Requires inspection in AdSense Privacy & messaging | Not verified |
| CSP reporting receiver source and tests | PR [#185](https://github.com/reevyexe/akram-digital.shop); 12 Node tests passed in dedicated GitHub Actions workflow | Pass |
| CSP dependency inventory | 25 HTML documents reviewed; inline-script/style footprint and third-party dependencies documented in `.github/security/csp-inventory.md` | Pass |
| CSP Worker preview deployment | Deployed as `reevyexe-csp-report-preview` on the account's workers.dev subdomain: [preview endpoint](https://reevyexe-csp-report-preview.akram-badi2002.workers.dev/health). Cloudflare architecture scan confirms workers.dev enabled, previews disabled, no custom domain/route, no resource bindings, and logs/traces disabled | Pass; isolated preview only |
| CSP Worker live endpoint checks | `GET /health` returned HTTP 200; valid legacy and Reporting API reports returned 204; malformed JSON and invalid report shape returned 400; unsupported media type returned 415 | Pass |
| CSP oversized-body and unsupported-method checks | Live preview browser tests: streamed body above 32 KiB returned 413; GET to report endpoint returned 405 | Pass |
| CSP report-only header integration | Not attached to production; policy still requires full dependency validation and a separate rollout decision | Not enabled |
| Enforced production CSP | Not enabled; existing site behavior remains unchanged | Intentionally not enabled |

## Remaining actions to close Phase 2

1. Merge PR #184 after owner approval; then confirm the live homepage/legal metadata and privacy-page script removal.
2. Merge PR #185 after owner approval; the preview Worker is already deployed separately and is not attached to the production domain.
3. Verify the European regulations message and privacy-policy URL inside AdSense Privacy & messaging, then test the consent experience for eligible regions.
4. Obtain Search Console URL Inspection if the connected Search Console account becomes available; Cloudflare analytics already verify the historical Googlebot 403 is resolved.
5. Keep leaked-password protection unchanged unless the owner later authorizes it.
6. Do not enable report-only or enforced CSP on production until the full dependency inventory is validated and the rollout is separately approved.

No production DNS, Cloudflare production routes, production response headers, Supabase auth settings, or production data were changed during this audit.
