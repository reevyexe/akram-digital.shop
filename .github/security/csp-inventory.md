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


## Per-document inline-code inventory

Counts are from a source scan of all 25 tracked HTML documents on this branch. Inline scripts exclude external `src` scripts; style blocks count `<style>` elements; style attributes count `style=` attributes; handlers count inline `on*` attributes.

| HTML document | Inline scripts | Style blocks | Style attributes | Inline event handlers |
|---|---:|---:|---:|---:|
| `compare/index.html` | 2 | 0 | 0 | 0 |
| `discover/index.html` | 1 | 0 | 0 | 0 |
| `index.html` | 4 | 1 | 0 | 1 |
| `journal/index.html` | 1 | 0 | 0 | 0 |
| `legal.html` | 1 | 1 | 0 | 0 |
| `members/index.html` | 1 | 0 | 0 | 0 |
| `owner/index.html` | 0 | 0 | 1 | 1 |
| `partners/index.html` | 1 | 0 | 0 | 0 |
| `redotpay/index.html` | 1 | 1 | 0 | 0 |
| `services/index.html` | 1 | 1 | 0 | 0 |
| `tournament/admin.html` | 1 | 1 | 1 | 0 |
| `tournament/archive.html` | 1 | 1 | 1 | 0 |
| `tournament/community.html` | 1 | 1 | 3 | 0 |
| `tournament/fixtures.html` | 1 | 1 | 1 | 0 |
| `tournament/friends.html` | 1 | 1 | 1 | 0 |
| `tournament/hub.html` | 1 | 1 | 1 | 0 |
| `tournament/index.html` | 0 | 0 | 2 | 0 |
| `tournament/login.html` | 1 | 0 | 3 | 0 |
| `tournament/notifications.html` | 1 | 1 | 1 | 0 |
| `tournament/official.html` | 1 | 1 | 1 | 0 |
| `tournament/profile.html` | 1 | 1 | 1 | 0 |
| `tournament/register.html` | 1 | 1 | 8 | 0 |
| `tournament/reset-password.html` | 1 | 0 | 2 | 0 |
| `tournament/rules.html` | 0 | 1 | 2 | 0 |
| `tournament/stats.html` | 1 | 1 | 1 | 0 |
| **Total** | **26** | **16** | **30** | **2** |

The 30 style attributes are separate from the 16 style blocks. A policy that accounts only for `<style>` blocks would still miss the inline-style footprint. The two event handlers are on the homepage and owner console; moving them into external scripts is preferable to allowing inline handlers.

## Observed external dependencies

The following origins are directly referenced by repository HTML, JavaScript or CSS. This is a source inventory, not a complete network capture of every third-party request initiated by Google or Supabase scripts.

| Origin | Observed use | CSP directive to evaluate |
|---|---|---|
| `https://www.googletagmanager.com` | GA4 script dynamically loaded by `assets/analytics.js` | `script-src` |
| `https://pagead2.googlesyndication.com` | AdSense loader on the homepage | `script-src`; inspect any ad frames/resources if ad units are later added |
| `https://cdn.jsdelivr.net` | Supabase JavaScript UMD library on owner and Arena pages | `script-src` |
| `https://pwghpvhuyxjfwvudvbwp.supabase.co` | Supabase REST, Functions and client API | `connect-src`; evaluate `wss:` for Realtime |
| `https://fonts.googleapis.com` | Google Fonts stylesheet linked by the homepage and imported by Arena CSS | `style-src` |
| `https://fonts.gstatic.com` | Google Fonts font files | `font-src` |

Same-origin JavaScript and CSS are used across the shop, owner console and Arena. External links to Analytics and Supabase dashboards are navigation links, not themselves CSP fetch dependencies. No remote image or CSS asset URLs were found in the nine reviewed first-party stylesheets; Google Fonts is the external CSS import.

The source inventory does not yet establish the complete runtime allowlist for AdSense, GA4, Supabase Realtime or browser-created frames. A browser network capture across the actual flows is still required before authoring a final report-only policy. PR #184 removes the GA4 loader from `legal.html`; this inventory is based on the current `main` baseline, where that change is not yet merged.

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

- The Worker source and 13-test suite were merged in PR #185 at `ee67e8f`.
- The Pages deployment workflow uses `actions/upload-pages-artifact@v5` with the repository root as input; that action explicitly excludes `.github`, so these internal security files are not included in the published Pages artifact.
- An isolated preview Worker is deployed on the account's workers.dev subdomain and has passed live endpoint tests for valid reports, invalid reports, oversized bodies and unsupported methods.
- The preview has no custom domain, production route, DNS record, resource binding, log persistence or trace persistence.
- No production CSP header or response-header rule has been changed.
