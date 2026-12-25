# Phase 3 — Revenue foundation

Updated: 2026-12-26

## Scope

Make Reevyexe's existing affiliate storefront measurable and commercially useful without replacing the shop, changing Arena, or introducing paid infrastructure.

## Completed

### Live Supabase content

- Corrected the published RedotPay referral product to the user's confirmed destination: `https://url.hk/a/ywy6fk`.
- Published the LDShop partner record and `ldshop-efootball-gp` product using the existing affiliate URL: `https://chain.ldshop.gg/T4WCkP3sx/efootball-gp?aff_short=reevyexe`.
- The LDShop product has no displayed price. Current package prices, regional eligibility, payment methods and fulfilment remain provider-controlled.
- Current recorded catalogue baseline: 9 published offers; 3 published directory listings (Surfshark, AdGuard and LDShop); 0 published campaigns; 0 published member benefits; 0 published journal articles. RedotPay remains a published referral product while its directory partner record is draft.

### Code and production release

- PR #187 merged the Phase 3 affiliate funnel, consent gating, gaming offer, homepage LDShop presentation, RedotPay landing-page CTA and bilingual partnership inquiry path.
- PR #191 repaired the homepage stylesheet regression, added a static LDShop fallback, corrected affiliate URL precedence and strengthened consent persistence/withdrawal.
- PR #192 refreshed production asset cache versions and stabilized live offer/browser checks.
- PR #193 recorded release verification.
- Latest `main` commit at this update: `efc28a64f9c4bf3a28fbd4b0595d49c441d13541`. GitHub Pages deployment for that commit completed successfully.

### Verification evidence

- PR #191's first live browser run failed; it is not counted as a passing verification.
- The subsequent PR #192 live browser run passed 48 read-only checks across desktop and mobile.
- Checks covered the homepage and bilingual partner disclosures, optional-tracking rejection, legal/privacy language controls, Discover, RedotPay, Services, Partners, Compare, Journal, Members, and the checked public Arena routes.
- The run confirmed the live LDShop card identity, Gaming filter, affiliate destination and the 9-offer catalogue state.
- Two optional authenticated Arena-owner tests were skipped because disposable test credentials were not configured. No claim is made that those owner-only actions were tested.
- No Arena application code or production tournament data was changed by Phase 3.

## Analytics and affiliate attribution

- GA4 and Impact are separately gated by visitor choices. The privacy panel supports reject, customize and later withdrawal, with localStorage and first-party-cookie persistence.
- GA4 uses measurement ID `G-M27L5GF8SM`. The implementation emits `page_view`, `affiliate_click`, `referral_click` and `outbound_click`; partner-click parameters include `partner`, `link_domain`, `page_path`, and, where available, `product_id`.
- Impact is loaded only after affiliate-attribution consent.
- Browser tests cover the consent logic and product-level event construction in the test environment. The live browser run verified the opt-out path and that optional trackers do not load before a choice.
- **Not yet verified:** actual event receipt in the GA4 property or Impact account. No connected account-side reporting integration is available in the current project tools. Do not claim live GA4 events, Impact clicks or affiliate conversions until checked in those dashboards.
- In GA4, after receipt is confirmed, register `product_id` and `partner` as event-scoped custom dimensions. Consider marking `affiliate_click` and `referral_click` as key events if that matches the reporting goal.

## Payment readiness

The storefront remains a saved-items and manual-enquiry flow. It does not create payable orders, collect payments or manage fulfilment. Do not add a checkout button until merchant approval, exact offer/pricing, delivery, support, refund terms and a working settlement route are established.

### Provider findings

- **RedotPay Connect:** its current public flow says merchant receipts are credited as USDT/USDC and withdrawn to a bank account in local currency. Public information does not confirm withdrawal to a personal external wallet or Algeria merchant approval. The user has no bank account, so this is not yet a viable selected route.
- **Chargily Pay:** its current terms allow an Algerian national or a person legally residing in Algeria to apply as an individual or legal entity. If the merchant site is not registered in the commercial/trades register, Chargily says it must be able to verify the merchant's identity, customer support and location. It supports CIB and EDAHABIA and denominates transactions in DZD.
- Chargily's current public pricing lists a free Starter allowance of 300 transactions or 300,000 DZD; published paid plans are Comfort 1.5%, Supreme 3%, and Elite 4.5%, with plan-specific limits. Additional withdrawals and refunds may incur fees.
- **Still unresolved:** the currently accepted Chargily payout destination for this merchant profile (especially CCP/postal account or cash), individual-account approval and actual verification requirements. Do not integrate until Chargily confirms these points.
- No payment provider has been approved, connected or integrated. No online payment collection is enabled.

## Remaining work

1. Verify GA4 event receipt and register the event-scoped custom dimensions in the GA4 property.
2. Verify Impact link transformation, click receipt and referral attribution in the Impact partner dashboard.
3. Confirm Chargily's current individual-merchant eligibility and payout destination, or obtain written confirmation from RedotPay Connect that an Algeria merchant can settle without a bank account.
4. Select one Reevyexe-owned sellable product/service and define exact price, currency, availability, delivery, support and refund/cancellation terms.
5. Only after the previous gates are met, design server-side order records, payment creation, signed/idempotent webhooks and sandbox tests before production checkout.
6. Use the partnership inquiry path to pursue sponsors. No sponsor agreement or revenue is claimed until one is confirmed.
7. Continue the separate AdSense account review and Google-certified CMP requirements under the Phase 2 ledger. The analytics preference panel is not an AdSense CMP.

## Separate backlog

- PR #183 remains open as a draft and unmerged. It pre-renders eight offers, while the current recorded catalogue baseline is nine offers. Its branch is not merge-ready; rebase/reconcile the catalogue and rerun browser/mobile checks before reconsidering it.
- Phase 2's production CSP report-only rollout remains deferred pending runtime-dependency and privacy-safe inspection work and separate approval.

## Safety boundaries

- No Arena production data changed.
- No payment provider connected and no checkout enabled.
- No AdSense CMP or personalized advertising claimed.
- No production CSP change made.
- Do not merge or deploy additional changes without the required review and approval.
