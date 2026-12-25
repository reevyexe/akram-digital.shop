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

### RedotPay correction

RedotPay personal multi-currency accounts and RedotPay Connect merchant settlement are separate products. The earlier assessment that Connect only supports bank withdrawals was incomplete: RedotPay's current Connect digital-services page explicitly says merchants can withdraw to a wallet or bank.

- Connect receives USDT/USDC. Its current digital-services page is internally inconsistent about payout destination: one section describes withdrawing local currency to a bank, while its "How It Works" steps explicitly say merchants can withdraw to a wallet or bank after choosing a withdrawal currency. The main Connect landing page's illustrated flow describes bank payout in local currency. This is an official mention of wallet withdrawal, but the exact eligible destinations are not consistently documented.
- Treat wallet withdrawal as unverified until RedotPay confirms in writing which wallet types/networks are supported for merchant settlement, whether a RedotPay personal account qualifies, and whether the route is available to an Algeria-based merchant.
- Connect's API onboarding documentation says merchants must complete merchant verification; an account manager configures the settlement method and links the settlement account. Developer access follows verification.
- Connect API FAQ describes standard T+1 settlement in USD for merchants. The main marketing page advertises T+0 crediting to the Connect balance; the exact merchant payout timing must be confirmed in the account offer.
- The main Connect page advertises a 1% transaction fee and no setup/monthly fee. Confirm actual pricing, limits, reserves, refunds and withdrawal fees.
- The merchant application offers a sole-proprietor/individual application route, but does not guarantee acceptance. The current RedotPay unsupported-country list does not list Algeria; this personal-service registration list is not proof of Connect merchant availability.
- **Still unverified:** Algeria-based merchant approval, accepted wallet type/network, currencies, limits, holds, fees, payout schedule, and whether the user's personal RedotPay account can lawfully receive merchant proceeds. Do not route business proceeds into a personal account unless RedotPay confirms it is permitted.
- Personal RedotPay funding accounts separately offer USD/EUR/GBP receiving details subject to country/account eligibility. EUR/GBP bank withdrawals are documented. USDs token is not withdrawable; do not confuse it with a fiat USD balance. Personal-account capabilities do not establish merchant payout permission.

Official references:
- https://www.redotpay.com/redotpay-connect
- https://www.redotpay.com/redotpay-connect/digital-services
- https://redotpay.readme.io/docs/welcome-to-redotpay-connect
- https://www.redotpay.com/redotpay-connect/contact-us
- https://helpcenter.redotpay.com/en/articles/11990965-what-details-will-i-receive-after-opening-an-account
- https://helpcenter.redotpay.com/en/articles/11991671-can-i-withdraw-eur-or-gbp-to-a-bank-account
- https://helpcenter.redotpay.com/en/articles/10693389-can-i-withdraw-usds
- https://helpcenter.redotpay.com/en/articles/10339263-unsupported-countries-regions

### Other providers

- **Chargily Pay:** current public terms allow qualifying Algerian individuals to apply, and it supports CIB/EDAHABIA in DZD. Individual approval and exact payout destination (including whether CCP/postal or cash is supported) remain to be confirmed in writing.
- **Binance Pay:** merchant onboarding is separate from a personal Binance account and is not approved or connected.
- **ALPAY:** do not select until its bank/RIB settlement requirement can be met.

## Remaining work

1. Get written RedotPay Connect confirmation for Algeria sole-proprietor/individual onboarding, wallet settlement, accepted wallet type/network, currencies, fees, holds and payout schedule.
2. Confirm whether the approved merchant settlement account can be the user's own RedotPay personal multi-currency account or must be a distinct business/external wallet.
3. Verify GA4 event receipt and register the event-scoped custom dimensions in the GA4 property.
4. Verify Impact link transformation, click receipt and referral attribution in the Impact partner dashboard.
5. Confirm Chargily's current individual-merchant eligibility and payout destination as a fallback.
6. Select one Reevyexe-owned sellable product/service and define exact price, currency, availability, delivery, support and refund/cancellation terms.
7. Only after the previous gates are met, design server-side order records, payment creation, signed/idempotent webhooks and sandbox tests before production checkout.
8. Use the partnership inquiry path to pursue sponsors. No sponsor agreement or revenue is claimed until one is confirmed.
9. Continue the separate AdSense account review and Google-certified CMP requirements under the Phase 2 ledger. The analytics preference panel is not an AdSense CMP.

## Separate backlog

- PR #183 remains open as a draft and unmerged. It pre-renders eight offers, while the current recorded catalogue baseline is nine offers. Its branch is not merge-ready; rebase/reconcile the catalogue and rerun browser/mobile checks before reconsidering it.
- Phase 2's production CSP report-only rollout remains deferred pending runtime-dependency and privacy-safe inspection work and separate approval.

## Safety boundaries

- No Arena production data changed.
- No payment provider connected and no checkout enabled.
- No AdSense CMP or personalized advertising claimed.
- No production CSP change made.
- Do not merge or deploy additional changes without the required review and approval.
