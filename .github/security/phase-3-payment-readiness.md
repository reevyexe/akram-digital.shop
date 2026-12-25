# Phase 3 — Payment provider readiness assessment

Updated: 2026-12-26

## Current state

The storefront currently has a saved-items and manual-enquiry flow. It does not create payable orders, collect payments, or manage fulfilment. Do not expose a checkout button until a merchant account is approved and the site has a defined product/service offer with price, availability, delivery and refund terms.

## Provider candidates

### 1. Chargily Pay — strongest local Algeria candidate to verify

- Current public terms allow a merchant over 18 who is an Algerian national or legally resident in Algeria to apply as an individual or legal entity.
- The terms say the merchant site should be registered in the commercial register or register of trades and crafts. If it is not registered, the site must allow Chargily to verify the merchant's identity, customer support and location. This is not a guarantee of acceptance.
- Current public payment methods include CIB and EDAHABIA. Transactions and receipts are denominated in DZD.
- Current public pricing lists a free Starter plan covering 300 transactions or 300,000 DZD. Published paid tiers are Comfort at 1.5%, Supreme at 3%, and Elite at 4.5%. Additional withdrawals may incur 1.5% (minimum 150 DZD); refunds carry 2% (minimum 20 DZD, maximum 2,000 DZD). Confirm the applicable plan and fees with Chargily before integration.
- The current public pricing page describes the number of free payouts per plan and the terms describe payout holds, but the current public pages reviewed do not establish the actual payout destination available to this merchant (for example CCP/postal account, bank account or cash).
- **Required before selection:** obtain written confirmation of individual-account approval, required documentation, settlement/payout destination, payout timing, and whether the merchant can receive funds without a bank account.

Official references:
- https://chargily.com/business/pay/term
- https://chargily.com/business/pay/pricing
- https://chargily.com/business/pay/help

### 2. RedotPay Connect — crypto customer payments, bank settlement shown publicly

- The current public product page says customers can pay with supported cryptocurrencies and the merchant receives USDT or USDC.
- The displayed withdrawal flow sends the stablecoin balance to a bank account and pays out in local currency. The public information reviewed does not confirm withdrawal to a personal external wallet or direct stablecoin wallet settlement.
- The contact form allows an applicant to identify as a registered legal entity or as a sole proprietorship/individual. That only permits an inquiry; it does not guarantee KYB approval or Algeria onboarding.
- Public pricing advertises a 1% transaction fee and T+0 crediting on the main product page. A separate digital-services page describes next-business-day settlement; confirm the actual terms, fees and settlement schedule in the merchant offer.
- Integration requires merchant credentials, an RSA key pair, server-side request signing and signed webhook verification. The private key must remain server-side; webhook handling must be signature-verified and idempotent.
- **Required before selection:** written confirmation of Algeria merchant onboarding and whether settlement can be made to a non-bank crypto wallet. If bank-account withdrawal is mandatory, it does not fit a merchant without a bank account.

Official references:
- https://www.redotpay.com/redotpay-connect
- https://www.redotpay.com/redotpay-connect/contact-us
- https://www.redotpay.com/redotpay-connect/digital-services
- https://docs.redotpay.com/docs/en/api-reference/getting-started
- https://docs.redotpay.com/docs/en/api-reference
- https://docs.redotpay.com/docs/en/api-reference/webhook
- https://docs.redotpay.com/docs/en/api-reference/signature

### 3. Binance Pay — not selected

- Merchant onboarding is separate from a personal Binance account and requires merchant approval and API integration.
- Do not build around a personal Binance Pay QR or personal transfer as if it were a merchant checkout.

Official references:
- https://merchant.binance.com/en
- https://developers.binance.info/en/docs/products/binance-pay-merchant/authentication

### 4. ALPAY — not selected without an Algerian bank account

The previously reviewed merchant documentation says settlements go to the Algerian bank account/RIB linked to the merchant profile. Do not select it unless that settlement requirement can be met.

Official reference:
- https://alpay.io/en/business

## Decision gates before checkout implementation

1. Confirm Chargily's individual-merchant approval requirements and exact payout destination, especially whether CCP/postal or cash payout is currently supported.
2. If considering RedotPay Connect, confirm Algeria onboarding and whether external-wallet settlement is supported; do not infer this from the personal RedotPay wallet.
3. Choose one Reevyexe-owned product or service, with exact price, currency, availability, delivery time, refund/cancellation terms and support process.
4. Confirm the merchant account and credentials.
5. Add server-side order records and a secure order-status lifecycle before creating payment orders.
6. Test the complete sandbox flow, including failed/expired payments, duplicate webhooks, refunds and delivery, before production activation.

No payment provider has been connected, no merchant account approval has been verified, and no checkout has been built.
