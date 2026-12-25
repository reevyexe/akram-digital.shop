# Phase 3 — Payment provider readiness assessment

Updated: 2026-12-25

## Current state

The storefront currently has a saved-items and manual enquiry flow. It does not create payable orders, collect payments, or manage fulfilment. Do not expose a checkout button until a merchant account is approved and the site has a defined product/service offer with price, availability, delivery and refund terms.

## Provider candidates

### 1. RedotPay Connect — best fit to investigate for crypto settlement

- RedotPay Connect accepts stablecoin payments and credits merchant balances in USDT/USDC. Its public page describes withdrawal to a bank account in local currency; it does not establish that a merchant can withdraw directly to a personal wallet. Confirm the actual settlement destinations before relying on it.
- RedotPay's business contact form explicitly asks whether the applicant is a registered legal entity or operates as a sole proprietorship/individual. This means an unincorporated applicant can submit an inquiry; it does not guarantee approval. The public page advertises a 1% transaction fee and T+0 stablecoin crediting; confirm the current commercial offer with RedotPay.
- Merchant verification (KYB) is required. Confirm Algeria onboarding, acceptable business activity, sole-proprietor documentation, and whether settlement can go to a crypto wallet (rather than only a bank account) before integration.
- Technical integration requires a merchant appKey, an RSA key pair, server-side request signing, and signed webhook verification. Create the order on a trusted server, keep the private key in server-side secrets, and update order status only from verified, idempotent webhooks.
- Candidate integration architecture: Supabase Edge Function creates the payment order; a separate webhook Edge Function verifies the signature and updates an order record. Never call the merchant API directly from browser JavaScript.

Official references:
- https://www.redotpay.com/redotpay-connect
- https://www.redotpay.com/redotpay-connect/contact-us
- https://docs.redotpay.com/docs/en/api-reference/getting-started
- https://docs.redotpay.com/docs/en/api-reference
- https://docs.redotpay.com/docs/en/api-reference/webhook

### 2. Chargily Pay — strongest local Algeria candidate to investigate

- Its merchant terms allow an individual or legal entity of Algerian nationality or legally resident in Algeria.
- A merchant site should be registered in the commercial register or trades/crafts register. If it is not registered, the website must allow Chargily to verify the merchant's identity, customer support and location; a valid phone number and email are required.
- The commercial offer must clearly state product/service characteristics, price including taxes, availability, terms, fees, delivery times, after-sales/warranty and cancellation conditions.
- It accepts CIB and EDAHABIA payments; receipts and transactions are denominated in DZD. It is therefore a local-customer option, not the crypto-settlement option.
- Public pricing currently lists a free Starter tier for 300 transactions or 300,000 DZD volume. Published paid tiers list 1.5%, 3% and 4.5% transaction fees, with plan-specific minimums/maximums, payout limits and balance holds. Refunds and excess withdrawals have separate fees.
- A commercial presentation says withdrawals may be made through bank accounts, postal accounts or cash. This is older material; confirm the currently available payout methods with Chargily before relying on it, especially if no bank account is available.
- Confirm whether the current site and an individual seller without a commercial register can pass verification before implementing.

Official references:
- https://chargily.com/business/pay/term
- https://chargily.com/business/pay/pricing
- https://chargily.com/business/pay/help
- https://chargily.com/files/Pre%CC%81sentation_Commercial_Chargily_Pay_FR.pdf

### 3. Binance Pay — not selected

- Merchant onboarding is separate from a personal Binance account and requires an entity Binance account, company website/store information, an application, agreement and API integration.
- Binance's published restricted-industry policy includes high-risk activities and certain prepaid card top-ups. Algeria is not named in the current unsupported-country list, but that is not a guarantee of merchant approval.
- Do not build around a personal Binance Pay QR or personal transfer as if it were a merchant checkout.

Official references:
- https://merchant.binance.com/en
- https://www.binance.com/en/support/faq/detail/942c5c12e00b494e9bc3e2ab31f7da19
- https://developers.binance.info/en/docs/products/binance-pay-merchant/authentication

### 4. ALPAY — not suitable without an Algerian bank account

ALPAY's public merchant documentation says settlements go to the Algerian bank account/RIB linked to the merchant profile. Do not select it unless that settlement requirement can be met.

Official reference:
- https://alpay.io/en/business

## Decision gates before checkout implementation

1. Confirm whether RedotPay Connect will approve an Algeria-based sole proprietor and allow wallet settlement; otherwise confirm Chargily's current postal-account/cash payout options.
2. Choose one sellable Reevyexe-owned product or service, with exact price, currency, availability, delivery time, refund/cancellation terms and support process.
3. Confirm the merchant account, credentials and webhook setup.
4. Add a server-side order record and status lifecycle before creating payment orders.
5. Test the complete sandbox flow, including failed/expired payments, duplicate webhooks, refunds and delivery, before production activation.

No payment provider has been connected or account created by this assessment.
