# Phase 3 — Payment provider readiness assessment

Updated: 2026-12-26

## Current state

The storefront currently has a saved-items and manual-enquiry flow. It does not create payable orders, collect payments, or manage fulfilment. Do not expose a checkout button until a merchant account is approved and the site has a defined product/service offer with price, availability, delivery and refund terms.

## RedotPay Connect — active primary candidate; merchant approval and Algeria settlement remain to verify

### Important distinction

RedotPay personal multi-currency accounts and RedotPay Connect merchant settlement are separate products. Personal account capabilities must not be assumed to be merchant settlement capabilities. However, RedotPay's own current Connect materials explicitly describe both wallet and bank withdrawal routes; the previous assessment that Connect only supports bank withdrawal was incomplete.

### What official Connect sources currently confirm

- Customers pay with supported crypto; merchant receipts are credited as USDT or USDC.
- The current Connect digital-services page contains two different descriptions: its general "Accept Crypto. Withdraw to Your Bank" section shows a bank-account payout, while its "How It Works" steps explicitly say "Withdraw to your wallet or bank" after choosing a withdrawal currency. The main Connect landing page's illustrated payout flow also describes sending funds to a bank in local currency. Therefore, wallet withdrawal is mentioned in official marketing material, but the actual eligible merchant settlement destinations are not consistently documented across the pages.
- The public pages do not identify which wallet types/networks qualify for merchant settlement, whether a RedotPay personal account is an eligible destination, or whether wallet payout is available to an Algeria-based merchant. Treat wallet payout as a question for written confirmation, not as an approved/verified route.
- The current Connect API onboarding documentation says merchants must complete merchant verification; an account manager sets up the settlement method and links the settlement account. Developer access is enabled after merchant/developer verification.
- The current Connect API FAQ describes standard T+1 settlement in USD for merchants, while the main product page advertises T+0 crediting to the Connect balance. These refer to different stages or pages; confirm actual merchant payout timing in the written offer.
- The main Connect marketing page advertises a 1% transaction fee and no setup/monthly fee. Confirm actual pricing, reserves, limits, refunds and payout fees with the account manager.
- The Connect application asks whether the business is a registered legal entity or operates as a sole proprietorship/individual. This confirms an individual/sole-proprietor application route exists, not guaranteed approval.
- RedotPay's public unsupported-country list does not list Algeria as of its November 10, 2026 update. This list concerns RedotPay stablecoin payment-service registration/KYC; it is not proof that Connect merchant onboarding is available in Algeria.

### What remains unconfirmed for Reevyexe

1. Whether Connect currently accepts an Algeria-based sole proprietor/individual with Reevyexe's actual business status.
2. Whether wallet withdrawal is available for this merchant profile and whether the destination can be the user's own RedotPay personal multi-currency account or an external self-custody wallet.
3. Supported withdrawal networks, currencies, minimums, limits, fees, reserve/hold rules and payout timing for the approved Algeria profile.
4. Required KYB/KYC documents, source-of-funds requirements, website/terms/refund requirements and permitted business categories.
5. Whether the user's personal RedotPay account may lawfully receive business/merchant proceeds. Do not route business proceeds into a personal funding account unless RedotPay explicitly confirms this is permitted.

### Official references

- Connect overview and pricing: https://www.redotpay.com/redotpay-connect
- Connect digital-services page (explicit wallet or bank withdrawal): https://www.redotpay.com/redotpay-connect/digital-services
- Connect merchant onboarding/API FAQ (T+1 USD; account manager links settlement account): https://redotpay.readme.io/docs/welcome-to-redotpay-connect
- Connect merchant application: https://www.redotpay.com/redotpay-connect/contact-us
- Connect API setup: https://docs.redotpay.com/docs/en/api-reference/getting-started
- RedotPay unsupported-country list (does not list Algeria in the Nov 10, 2026 list): https://helpcenter.redotpay.com/en/articles/10339263-unsupported-countries-regions

## RedotPay personal multi-currency account — separate personal capability

- Personal funding accounts can provide USD, EUR and GBP receiving details, subject to account/country availability.
- RedotPay's current Help Center explicitly confirms EUR/GBP withdrawals to linked same-currency bank accounts.
- The in-app USDs token must not be confused with a fiat USD account balance; RedotPay says USDs is not withdrawable to an external wallet or bank.
- Personal account international transfer converts supported crypto to local fiat and sends to supported personal bank accounts or e-wallets. The Help Center says business accounts are not supported as recipients for this feature.
- Personal funding account deposits must come from a personal bank account; corporate/business deposits may fail identity matching.
- Check the actual USD funding account and withdrawal options in the user's app; do not assume USD bank withdrawal is identical to EUR/GBP.
- Personal-account fiat features do not by themselves establish a compliant merchant payout route.

Official references:
- https://helpcenter.redotpay.com/en/articles/11990957-which-currencies-can-i-open-an-account-in
- https://helpcenter.redotpay.com/en/articles/11990965-what-details-will-i-receive-after-opening-an-account
- https://helpcenter.redotpay.com/en/articles/11991671-can-i-withdraw-eur-or-gbp-to-a-bank-account
- https://helpcenter.redotpay.com/en/articles/10693389-can-i-withdraw-usds
- https://helpcenter.redotpay.com/en/articles/11325255-common-questions-about-international-transfer
- https://helpcenter.redotpay.com/en/articles/11388117-how-to-send-crypto-and-receive-local-currency

## Other provider candidates

### Chargily Pay — local Algeria fallback to verify

- Current public terms allow a merchant over 18 who is an Algerian national or legally resident in Algeria to apply as an individual or legal entity.
- The terms say the merchant site should be registered in the commercial register or register of trades and crafts. If it is not registered, the site must allow Chargily to verify the merchant's identity, customer support and location. This is not a guarantee of acceptance.
- Current public payment methods include CIB and EDAHABIA. Transactions and receipts are denominated in DZD.
- Current public pricing lists a free Starter plan covering 300 transactions or 300,000 DZD. Published paid tiers are Comfort at 1.5%, Supreme at 3%, and Elite at 4.5%. Additional withdrawals and refunds may incur fees. Confirm the applicable plan and fees with Chargily before integration.
- Required before selection: obtain written confirmation of individual-account approval, required documents, payout destination, payout timing, and whether a bank account is required.

Official references:
- https://chargily.com/business/pay/term
- https://chargily.com/business/pay/pricing
- https://chargily.com/business/pay/help

### Binance Pay — not selected

Merchant onboarding is separate from a personal Binance account and requires merchant approval and API integration. Do not build around a personal Binance Pay QR or personal transfer as if it were a merchant checkout.

Official references:
- https://merchant.binance.com/en
- https://developers.binance.info/en/docs/products/binance-pay-merchant/authentication

### ALPAY — not selected without confirming settlement

The previously reviewed merchant documentation says settlements go to the Algerian bank account/RIB linked to the merchant profile. Do not select it unless that settlement requirement can be met.

Official reference:
- https://alpay.io/en/business

## Decision gates before checkout implementation

1. Get written RedotPay Connect confirmation for Algeria sole-proprietor/individual onboarding, wallet settlement, accepted wallet type/network, currencies, fees, holds and payout schedule.
2. Confirm whether the approved merchant settlement account can be the user's own RedotPay personal multi-currency account or must be a distinct business/external wallet.
3. Confirm Chargily's individual-merchant approval and exact payout destination as a local fallback.
4. Choose one Reevyexe-owned product/service with exact price, currency, availability, delivery, support and refund/cancellation terms.
5. Confirm merchant approval and obtain production credentials.
6. Add server-side order records and a secure order-status lifecycle before creating payment orders.
7. Test sandbox flows including failed/expired payments, duplicate webhooks, refunds and delivery before production activation.

No payment provider has been connected, no merchant account approval has been verified, and no checkout has been built.
