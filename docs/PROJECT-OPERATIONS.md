# Project operations and release guide

## Scope and architecture

Reevyexe Store and Reevyexe Arena are served as a static site from GitHub Pages at [reevyexe.store](https://reevyexe.store/).

- The storefront and Arena pages are HTML, CSS and browser JavaScript. There is no root `package.json` or frontend bundler in the current repository.
- Supabase provides Arena authentication, PostgreSQL data, Row Level Security, Storage and Edge Functions.
- Arena Edge Functions live in `supabase/functions/`: `arena-admin`, `arena-ai-review`, `manage-player-account`, `register-player` and `verify-email`.
- SQL changes are tracked in `tournament/migrations/`.
- Public Arena pages live under `tournament/`; keep owner/admin and account pages out of public discovery.

The storefront is an enquiry/contact experience. Do not describe the site as processing card payments or completing online checkout unless that functionality is deliberately implemented and verified.

## Branch and release policy

1. Work on a feature or fix branch; do not push directly to `main`.
2. Open a pull request targeting `main`.
3. Resolve conflicts and fix failed checks. Do not bypass branch protection, force-push, or disable required checks.
4. The active `main` ruleset requires the `browser-smoke` and `build` status checks. The current ruleset does not require an approving review; follow any later repository policy changes.
5. Merge only after both required checks pass and GitHub reports the PR mergeable.
6. A merge to `main` triggers the GitHub Pages deployment workflow. A successful artifact build alone is not proof of deployment; confirm the deployment job also succeeds.
7. After deployment, confirm the production browser-smoke workflow completes successfully.

Pull-request Pages validation packages the candidate site but does not deploy it. The production Pages workflow deploys from `main`.

## CI and test coverage

| Workflow / check | Purpose |
|---|---|
| `browser-smoke` | Playwright smoke checks for the storefront and public Arena pages on desktop and mobile. On PRs it serves and tests the PR checkout locally; on main/scheduled runs it tests the production site. |
| `build` | Packages the GitHub Pages artifact for PR validation. The production Pages workflow separately builds and deploys main. |
| `syntax` | Runs Node syntax checks over JavaScript files and inline HTML scripts. |
| `Arena Edge Function Checks` | Deno type-checks the five Arena Edge Functions, runs shared session tests, and checks selected security guards. |
| `Club Reservation Trigger PostgreSQL Integration` | Runs PostgreSQL 17 integration tests, migration replay and the 106-assertion Arena pgTAP suite against a synthetic CI baseline. |
| `Arena Migration SQL Static Check` | Checks migration-chain and pgTAP contracts. |
| `Arena 48-hour quota scheduling integration` | Tests the 48-hour scheduling migration and related SQL behavior. |

The public browser smoke suite currently checks the shop, Arena landing page, rules, login, registration, Community, Friends, Hub and Fixtures at desktop and mobile viewport sizes. It verifies page responses and basic browser health; it is not an authenticated feature test. Pull-request previews use a local static server and explicitly abort all `*.supabase.co` requests; the live player-profile lookup is skipped in that mode. Main-branch and scheduled runs target the public site and remain read-only.

### Database test boundary

The PostgreSQL integration baseline is synthetic and intentionally data-free. It validates migration behavior and database contracts in CI, but it is not a byte-for-byte replay of the private production schema. Do not treat a synthetic-baseline pass as proof that every production data state has been exercised.

The service-role-only function rate-limit RPC now removes bookkeeping counters older than 24 hours when called. Its live account-management caller uses a 600-second window. This cleanup does not define retention for enquiries, match evidence, moderation records, audit logs, archived players or tournament history.

Never point a destructive test, database reset, migration replay, or test fixture at production. Use isolated test projects/accounts and synthetic records. Apply production migrations only through an explicitly reviewed and authorized release procedure.

## Arena operational rules

- Registration closes atomically at the configured player capacity.
- The current first-tournament configuration is a 16-player cap, with four groups of four.
- When the quota is reached, the tournament is scheduled to start 48 hours later.
- The fixture scheduler runs independently of a browser session. It must not publish a new fixture while a prior result, no-show decision or required wait is unresolved.
- A both-absent fixture requires an explicit owner decision before bracket progression.
- A one-player no-show can be resolved as a 3–0 surrender under the tournament rules.
- Registration requires a valid Instagram profile link so opponents can contact one another. Existing players registered before this requirement must add their link in their profile before their first fixture.
- Screenshot AI review is optional and consent-gated. Without the required consent attestation, the screenshot must remain available for manual administrator review and must not be sent for AI processing.
- AI moderation of community submissions is separate from screenshot review. Treat all user-submitted text and evidence as untrusted input.

Check the live rules page before changing tournament policy: [Arena rules](https://reevyexe.store/tournament/rules.html).

## Authenticated production verification

The public smoke test does not authenticate and cannot prove owner permissions or ordinary-member denial. For a safe release verification:

1. Use a dedicated, disposable ordinary Arena test account with no real tournament history.
2. Use the legitimate owner account in a fresh authenticated session.
3. Confirm the owner-only removal control is not offered to the ordinary account.
4. Confirm a direct ordinary-account attempt to invoke the owner deletion action is rejected by the server.
5. With the owner account, remove only the disposable test player after exact-name confirmation and fresh reauthentication.
6. Verify the account/player cleanup and any required archive/audit behavior using authorized read-only checks.
7. Record the result without recording passwords, tokens, personal account details or real player data.

Do not use a real participant as the deletion test target. If no disposable account and authenticated owner session are available, record the test as blocked rather than substituting a public page-load check.

## Release evidence to retain

For each production release, record:

- PR URL and merge commit SHA.
- Required check names and conclusions.
- Production Pages build and deployment run URLs and conclusions.
- Production browser-smoke run URL and exact passed/failed route counts.
- Whether authenticated owner and ordinary-account checks were completed, skipped safely, or blocked.
- Migration identifiers applied, with no credentials or private user data.

A release is not fully end-to-end verified until both the owner and ordinary-account authorization paths have been exercised safely.
