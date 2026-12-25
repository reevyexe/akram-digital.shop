# Phase 3 — Revenue foundation

Updated: 2026-12-25 — post-deployment verification

## Scope

Make Reevyexe's existing affiliate storefront measurable and commercially useful without replacing the shop, changing Arena, or introducing paid infrastructure.

## Completed during Phase 3 preparation

### Live Supabase content

- Corrected the published RedotPay referral product from the stale destination `https://url.hk/i/en/sm045` to the user's confirmed referral destination `https://url.hk/a/ywy6fk`.
- Published an LDShop partner record and an `ldshop-efootball-gp` product record using the existing affiliate URL `https://chain.ldshop.gg/T4WCkP3sx/efootball-gp?aff_short=reevyexe`.
- The LDShop product has no displayed price. Current package prices, regional eligibility, payment methods and fulfilment remain provider-controlled.
- The live Discover page was rendered through Cloudflare Browser Rendering after the content changes. It displayed the RedotPay and LDShop products and no longer contained the old RedotPay URL.

### Merged implementation and deployment

- PR #187 — [Phase 3A affiliate funnel, consent gating and gaming offer](https://github.com/reevyexe/akram-digital.shop/pull/187) merged to `main` on 2026-12-25.
- Merge commit: `23b49ac0bc0d2e3b1449958defe216ecb7b7d5cb`.
- PR #188 — [homepage smoke-test timing correction](https://github.com/reevyexe/akram-digital.shop/pull/188) merged to `main` on 2026-12-25.
- Current `main` commit: `cf84a7390ea837df7c1a184340f20cbf6110ddbb`.
- GitHub Pages deployment for the current commit succeeded (Deploy GitHub Pages run `51853913460`; Pages build/deploy run `51853912314`).
- The post-merge live desktop/mobile browser suite passed 48 checks across the shop and Arena public routes (run `51853913417`).
- The first post-merge browser run found that the test asserted the LDShop card before the homepage's asynchronous Supabase product request had completed. Supabase logs confirmed the request returned HTTP 200 with all 9 published offers. PR #188 changed the test to wait for the live card; the rerun passed. No production product code or database change was needed for this correction.
- The two optional owner-only Arena tests were skipped because disposable test credentials were not configured. No claim is made that those authenticated owner actions were tested.

The implementation is now deployed. Only account-side measurement verification and the commercial decisions below remain.

## Current data baseline

- 9 published offers, including LDShop eFootball GP.
- 3 published directory listings: Surfshark, AdGuard and LDShop.
- RedotPay remains a published referral product; its directory partner record is still draft.
- 0 published campaigns.
- 0 published member benefits.
- 0 published journal articles.

## Payment-provider research

A separate internal assessment is recorded in `.github/security/phase-3-payment-readiness.md`. RedotPay Connect and Chargily Pay are the leading candidates to verify; neither has been approved or connected.

## Remaining work

1. Verify GA4 and Impact event receipt in their respective account dashboards. The browser suite verified consent behavior and the `dataLayer` event logic, but not receipt in the external provider accounts. In GA4, register `product_id` and `partner` as event-scoped custom dimensions and consider marking `affiliate_click` / `referral_click` as key events. The connected tools do not currently provide account-side conversion reporting.
2. Build an actual checkout and fulfilment workflow only after the sellable products/services, prices, payment provider/API credentials, settlement route, and fulfilment steps are defined. The current shop is a saved-items and manual enquiry flow; it does not collect online payments or manage orders. Do not represent it as a functioning checkout.
3. Use the new partnership inquiry path to pursue sponsors. No sponsor agreement or revenue is claimed until one is confirmed.
4. Revisit AdSense account review and its separate Google-certified CMP requirements under the Phase 2 ledger. The new analytics preference panel does not satisfy those requirements.

## Safety boundaries

- No Arena code or production tournament data changed.
- No online payment collection enabled.
- No AdSense CMP or personalized advertising claimed.
- PR #187 changed production storefront presentation and consent-gated tracking; PR #188 changed only the browser smoke test. Neither changed Arena application code or tournament data.
