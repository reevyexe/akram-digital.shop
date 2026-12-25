# Phase 3 — Revenue foundation

Updated: 2026-12-25

## Scope

Make Reevyexe's existing affiliate storefront measurable and commercially useful without replacing the shop, changing Arena, or introducing paid infrastructure.

## Completed during Phase 3 preparation

### Live Supabase content

- Corrected the published RedotPay referral product from the stale destination `https://url.hk/i/en/sm045` to the user's confirmed referral destination `https://url.hk/a/ywy6fk`.
- Published an LDShop partner record and an `ldshop-efootball-gp` product record using the existing affiliate URL `https://chain.ldshop.gg/T4WCkP3sx/efootball-gp?aff_short=reevyexe`.
- The LDShop product has no displayed price. Current package prices, regional eligibility, payment methods and fulfilment remain provider-controlled.
- The live Discover page was rendered through Cloudflare Browser Rendering after the content changes. It displayed the RedotPay and LDShop products and no longer contained the old RedotPay URL.

### Code branch

Branch: `phase-3/affiliate-funnel-foundation`

- Added a privacy preference panel that gates optional GA4 and Impact scripts behind explicit visitor choices. Visitors can reject, customize, and later change their choices.
- Updated the privacy notice to explain that the panel controls GA4 and Impact only. It is not an AdSense CMP.
- Added product slugs to Discover and Compare cards and included `product_id` in affiliate/outbound analytics events.
- Added LDShop partner presentation and an eFootball GP offer section to the homepage.
- Updated the RedotPay landing-page CTA to the confirmed customer referral URL.
- Added a bilingual partnership/sponsorship inquiry path to the partner directory.
- Expanded desktop/mobile browser smoke tests for consent, affiliate destinations and partner discovery.

The code branch is not deployed. Only the Supabase content changes above are live.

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

1. Run the PR checks and fix every failure. Verify the new consent flow and offer links in desktop and mobile browsers.
2. After the code is approved and deployed, verify GA4 and Impact event receipt in their respective account dashboards. In GA4, register `product_id` and `partner` as event-scoped custom dimensions and consider marking `affiliate_click` / `referral_click` as key events. The connected tools do not currently provide account-side conversion reporting.
3. Build an actual checkout and fulfilment workflow only after the sellable products/services, prices, payment provider/API credentials, settlement route, and fulfilment steps are defined. The current shop is a saved-items and manual enquiry flow; it does not collect online payments or manage orders. Do not represent it as a functioning checkout.
4. Use the new partnership inquiry path to pursue sponsors. No sponsor agreement or revenue is claimed until one is confirmed.
5. Revisit AdSense account review and its separate Google-certified CMP requirements under the Phase 2 ledger. The new analytics preference panel does not satisfy those requirements.

## Safety boundaries

- No Arena code or production tournament data changed.
- No online payment collection enabled.
- No AdSense CMP or personalized advertising claimed.
- No production code merged or deployed by this branch.
