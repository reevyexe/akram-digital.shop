# Reevyexe owner portal — rollout and operations

## Scope
The owner portal manages published offers/products, partner records, campaign banners, homepage copy, Journal articles, member-benefit listings, customer enquiries, and activity/security event logs. Public pages are /discover/, /compare/, /journal/, /partners/, and /members/. The private console is /owner/.

## Customer-facing pages
- Discover, Compare, Journal, Partners and Member Benefits are bilingual and read only published records.
- Product records carry pricing, regional availability, eligibility and affiliate-disclosure notes. Missing provider data is shown as a provider-check prompt rather than an invented price or availability claim.
- Member Benefits is a managed public catalogue; customer sign-in, loyalty points and stored-value balances are not part of this release.

## Security model
- The console calls owner-console, which requires a verified active Supabase session and checks public.tournament_admins.role = owner server-side.
- Browser code contains only the existing public/anon key. Never add the Supabase service-role key to GitHub Pages or a browser file.
- Public visitors can read published content only. Private partner program/referral notes, the enquiries inbox, drafts, activity log, security events, and rate-limit hashes are stored behind server-only access.
- Public enquiries go through submit-enquiry; it validates fields, checks a honeypot, applies a hashed-IP rate limit, and writes only submitted enquiry fields.
- submit-enquiry is intentionally configured with JWT verification disabled; it performs its own input validation, origin checks, and rate limiting. owner-console keeps JWT verification enabled.
- Referral links must not be described as approved affiliate partnerships unless approval is documented.
- The portal does not report commissions or revenue unless confirmed provider data is added. GA4 reporting API access is not configured by this change.

## Safe rollout sequence
1. The additive owner portal migration is applied to production as version 20261217001419 and tracked at supabase/migrations/20261217001419_owner_portal_foundation.sql.
2. The owner-console and submit-enquiry Edge Functions are deployed. owner-console requires JWT verification; submit-enquiry performs its own origin, validation, honeypot, and rate-limit checks.
3. CI applies the schema to a disposable PostgreSQL 17 service and verifies public read filters, anonymous denial for the private enquiry inbox, service-role enquiry writes, private partner notes, owner-only functions and the service-role-only rate-limit function. The rate-limit RPC removes expired counters older than 24 hours during normal use; it does not purge enquiry or customer records.
4. The production owner role is present. Sign in with the existing owner account at /tournament/login.html, then open /owner/ and test draft/published content, settings, and a test enquiry.
5. The storefront frontend remains on PR #131 until its final checks pass and the PR is merged.
6. Never put the service-role key in browser code or commit secrets to the repository.

## Backups and recovery
The owner portal links to Supabase backup controls but does not create backups or change retention settings. Confirm backup/PITR entitlement and retention in Supabase. Before major schema or content changes, export a database backup and test restoration into a separate project/branch. Record the restore point and verify public pages and owner access after restoration.

## Analytics
GA4 Measurement ID G-M27L5GF8SM remains the source for traffic and outbound/affiliate click reporting. The portal displays that reporting API is not connected; it does not fabricate sessions, conversion rates, sales, or commissions. Connect the GA4 Data API only after securely configuring server-side credentials and read-only scopes.
