# Phase 3 — Payment provider readiness assessment

Updated: 2026-12-26

## Current state

The storefront currently has a saved-items and manual-enquiry flow. It does not create payable orders, collect payments, or manage fulfilment. Do not expose a checkout button until a merchant account is approved and the site has a defined product/service offer with price, availability, delivery and refund terms.

## RedotPay — distinguish personal multi-currency accounts from merchant settlement

The earlier assessment was too broad because it conflated RedotPay's personal multi-currency account and fiat-transfer features with RedotPay Connect merchant settlement.

### Personal RedotPay account

Official RedotPay Help Center documentation currently states:

- Personal funding accounts can be opened in USD, EUR and GBP, subject to country/region availability and account eligibility.
- The app supplies currency-specific deposit details: USD account number and SWIFT/BIC; EUR IBAN; GBP account number and sort code.
- The account can receive electronic bank transfers and the deposited fiat balance can be used in the app, swapped, sent internationally or withdrawn.
- RedotPay explicitly confirms EUR and GBP withdrawals to a linked bank account in the same currency.
- RedotPay's international transfer feature converts supported crypto balances into fiat and sends to supported bank accounts or e-wallets; availability, fees and limits depend on destination/currency.
- **Important distinction:** the in-app "USDs" digital token is not withdrawable to an external wallet or bank. Do not confuse USDs with a fiat USD personal funding-account balance.
- Personal funding account availability depends on the country/region and must be checked inside the app under Deposit > Fiat.
- RedotPay says deposits to a personal funding account must come from a personal bank account; deposits from corporate/business accounts may fail identity matching.
- The current public Help Center page explicitly confirms EUR/GBP bank withdrawal. Do not assume a USD bank-withdrawal rail is identical without checking the actual USD account's Withdraw screen and current supported route.

Official references:
- https://helpcenter.redotpay.com/en/articles/11990957-which-currencies-can-i-open-an-account-in
- https://helpcenter.redotpay.com/en/articles/11990956-which-countries-and-regions-can-open-a-personal-funding-account
- https://helpcenter.redotpay.com/en/articles/11990965-what-details-will-i-receive-after-opening-an-account
- https://helpcenter.redotpay.com/en/articles/11990973-how-can-i-use-my-usd-gbp-or-eur-balance-after-depositing
- https://helpcenter.redotpay.com/en/articles/11991671-can-i-withdraw-eur-or-gbp-to-a-bank-account
- https://helpcenter.redotpay.com/en/articles/10693389-can-i-withdraw-usds
- https://helpcenter.redotpay.com/en/articles/11325255-common-questions-about-international-transfer
- https://helpcenter.redotpay.com/en/articles/11388117-how-to-send-crypto-and-receive-local-currency

### RedotPay Connect merchant settlement

- RedotPay Connect is a separate merchant product, not the same thing as a personal funding account.
- Its public product page describes merchant receipts in USDT/USDC and displays a withdrawal flow to a bank account with local-currency payout.
- The public information reviewed does not establish whether Connect can settle directly to a personal RedotPay multi-currency account, an external crypto wallet, or a non-bank RedotPay fiat account.
- The Connect contact form allows applicants to identify as a registered legal entity or sole proprietor/individual; that does not guarantee approval or establish Algeria availability.
- **Required before selection:** ask RedotPay Connect in writing whether an Algeria-based sole proprietor/individual can be onboarded, whether merchant proceeds can settle to the user's own RedotPay personal multi-currency account or external wallet, which currencies and account-name matching rules apply, and what documents are required.
- Do not route business proceeds into a personal funding account unless RedotPay explicitly confirms this is permitted under its account and merchant terms.

Official references:
- https://www.redotpay.com/redotpay-connect
- https://www.redotpay.com/redotpay-connect/contact-us
- https://docs.redotpay.com/docs/en/api-reference/getting-started
- https://docs.redotpay.com/docs/en/api-reference/webhook
- https://docs.redotpay.com/docs/en/api-reference/signature

## Other provider candidates

### Chargily Pay — strongest local Algeria candidate to verify

- Current public terms allow a merchant over 18 who is an Algerian national or legally resident in Algeria to apply as an individual or legal entity.
- The terms say the merchant site should be registered in the commercial register or register of trades and crafts. If it is not registered, the site must allow Chargily to verify the merchant's identity, customer support and location. This is not a guarantee of acceptance.
- Current public payment methods include CIB and EDAHABIA. Transactions and receipts are denominated in DZD.
- Current public pricing lists a free Starter plan covering 300 transactions or 300,000 DZD. Published paid tiers are Comfort at 1.5%, Supreme at 3%, and Elite at 4.5%. Additional withdrawals may incur 1.5% (minimum 150 DZD); refunds carry 2% (minimum 20 DZD, maximum 2,000 DZD). Confirm the applicable plan and fees with Chargily before integration.
- **Required before selection:** obtain written confirmation of individual-account approval, required documentation, settlement/payout destination, payout timing, and whether the merchant can receive funds without a bank account.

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

1. Confirm RedotPay Connect's Algeria merchant onboarding and whether it can settle merchant proceeds to an account the user can lawfully use (personal RedotPay multi-currency account or external wallet); obtain the answer in writing.
2. Separately confirm the user's exact personal USD/EUR/GBP funding and withdrawal rails in the app. Personal-account availability varies by region; EUR/GBP bank withdrawal is explicitly documented, while USD fiat withdrawal must not be confused with non-withdrawable USDs tokens.
3. Confirm Chargily's individual-merchant approval requirements and exact payout destination as a fallback.
4. Choose one Reevyexe-owned product or service, with exact price, currency, availability, delivery time, refund/cancellation terms and support process.
5. Confirm the merchant account and credentials.
6. Add server-side order records and a secure order-status lifecycle before creating payment orders.
7. Test the complete sandbox flow, including failed/expired payments, duplicate webhooks, refunds and delivery, before production activation.

No payment provider has been connected, no merchant account approval has been verified, and no checkout has been built.
