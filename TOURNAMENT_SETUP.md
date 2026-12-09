# Reevyexe Arena — Setup & Deployment

This branch contains the tournament implementation. It is not deployed automatically. Review the migration and functions before applying them to the connected Supabase project.

## Infrastructure

- Frontend: GitHub Pages at `https://reevyexe.store/tournament/`
- Supabase project ref: `pwghpvhuyxjfwvudvbwp`
- Supabase URL: `https://pwghpvhuyxjfwvudvbwp.supabase.co`
- Browser key: the public legacy `anon` key in `tournament/assets/tournament-supabase.js`, as explicitly requested. This key is intended for browser use; RLS is the security boundary. Supabase is deprecating legacy `anon`/`service_role` keys in early 2027; before that transition, migrate the browser key to the project's publishable key and the Edge Function admin client to the modern secret-key model.
- Never put `SUPABASE_SERVICE_ROLE_KEY` or `RESEND_API_KEY` in frontend files or commit them to Git.

## 1. Apply the SQL migration

1. Open the Supabase Dashboard for project `pwghpvhuyxjfwvudvbwp`.
2. Open **SQL Editor**.
3. Review `supabase/migrations/20261209180000_tournament_system.sql`.
4. Paste and run the migration.
5. Confirm the tables exist: `tournaments`, `clubs`, `groups`, `players`, `matches`, `match_reports`, `tournament_admins`, and `admin_audit_log`.
6. Confirm RLS is enabled on every table.
7. In **Integrations → Data API**, confirm the Data API is enabled and the `public` schema is in the exposed schemas list. The migration includes explicit minimum grants for public roles and the trusted service role; Supabase no longer assumes newly created tables should automatically be exposed.

The migration creates the first tournament in `draft` status with a maximum of 16 players. It deliberately does not open registration automatically.

### Add clubs

Use the Supabase Table Editor to insert the approved club catalogue into `public.clubs`. Add each club once. The database keeps `is_reserved` synchronized with registered/active player selections.

### Create the first tournament administrator

1. Create your own account through Supabase Auth (or invite your account).
2. In **Authentication → Users**, copy that user's UUID.
3. In the Table Editor, insert one row into `tournament_admins`:
   - `user_id`: your Auth UUID
   - `role`: `owner`

Do not make an admin role editable from the public website.

### Open registration

After clubs and the owner account are configured, use the Table Editor to change the tournament's status from `draft` to `registration_open`. Keep `max_players` at 16 unless the competition rules change.

The capacity trigger serializes registration attempts against the tournament row. A partial unique index independently prevents two active/registered players from holding the same club. The Edge Function also checks availability for a friendly response, but the database invariants are authoritative.

## 2. Configure email with Resend

1. Verify a sending domain in Resend.
2. Configure its DNS records (SPF and DKIM; publish a DMARC policy).
3. In Supabase Dashboard, open **Authentication → SMTP Settings** and enable custom SMTP.
4. Enter Resend's SMTP host `smtp.resend.com`, port `465` (or `587` with STARTTLS), username `resend`, password your Resend API key, and a sender address on your verified domain.
5. In Supabase **Authentication → URL Configuration**, set the Site URL to `https://reevyexe.store` and add `https://reevyexe.store/tournament/register.html` to the allowed redirect URLs.
6. Keep email confirmation enabled. Supabase Auth sends verification links through the configured SMTP provider.

For registration confirmation emails sent by the Edge Function, set these function secrets:

```sh
supabase secrets set RESEND_API_KEY=re_your_real_key
supabase secrets set RESEND_FROM_EMAIL="Reevyexe Arena <arena@your-verified-domain>"
```

Replace the example sender with an address on the domain verified in Resend. Never commit the real Resend key.

## 3. Deploy Edge Functions

Install and authenticate the Supabase CLI, then link the project:

```sh
supabase login
supabase link --project-ref pwghpvhuyxjfwvudvbwp
```

Set server-side secrets. The Supabase CLI/project already supplies the project URL and service role key to Edge Functions; do not copy either secret into browser code.

Deploy the functions from the repository root:

```sh
supabase functions deploy register-player
supabase functions deploy verify-email
supabase functions deploy submit-result
supabase functions deploy resolve-result
supabase functions deploy resolve-result
```

JWT verification should remain enabled for all four functions. The function code additionally validates the caller using Supabase Auth and checks the tournament role where required.

## 4. Publish the frontend

After the backend migration and functions are deployed and tested:

1. Ensure GitHub Pages publishes the repository root.
2. Confirm the canonical domain is `https://reevyexe.store`.
3. Publish the branch only after review and merge approval.
4. Visit:
   - `/tournament/register.html`
   - `/tournament/dashboard.html`
   - `/tournament/fixtures.html`

The CDN dependency is pinned to Supabase JS v2.49.1. The frontend contains only the public anon key.

## 5. Operational notes and security checks

- `register-player` requires a valid authenticated user with a confirmed email.
- The 16-player limit is enforced in PostgreSQL under a row lock, not merely by a browser-side count.
- Unique club ownership is enforced by a partial unique index on active/registered entries.
- `submit-result` creates a pending report; it never writes official scores.
- `resolve-result` is an additional admin-only function that approves/rejects reports and writes the official score after checking the caller's role.
- `resolve-result` is the only Edge Function that confirms official scores and checks `tournament_admins`.
- Player profile updates are restricted to the player's own row, and only `display_name` is writable through the Data API.
- Player email is not granted to public browser roles.
- CORS allowlists the production domain, GitHub Pages domain and local development origins. Update the allowlist if the site origin changes.
- CORS is not authentication. All privileged functions independently validate the JWT and authorization.
- Registration, email verification, result submission and result resolution use atomic per-user rate-limit counters in PostgreSQL (3, 10, 5 and 20 calls per 10 minutes respectively); Supabase Auth's own signup/OTP limits provide an additional layer.
- Registration confirmations and approved match-result notifications are sent directly through Resend. Match-result delivery attempts are recorded in the private `notification_log` table. Auth verification email delivery is handled by Supabase Auth's SMTP configuration.
- Scheduled reminders, automated email retries and a full admin UI are not included in this first backend increment.
- Before production use, test concurrent registrations, duplicate club attempts, unverified accounts, non-participant report attempts, player attempts to update scores, and non-admin calls to `resolve-result`.

## 6. Arena community features

The community feature migration is `supabase/migrations/20261209190000_arena_community.sql`. Apply it only after the base tournament migration has been reviewed and applied successfully.

- **Matchday Centre:** `/tournament/matchday.html` shows the next scheduled fixtures and latest confirmed results.
- **Golden Boot:** `/tournament/golden-boot.html` calculates each active player's goals from confirmed matches only.
- **Community Polls:** `/tournament/polls.html` displays open polls. Only signed-in active tournament players can vote, with one vote per poll. Results are returned as aggregate counts; individual votes are not exposed.
- **Arena News:** `/tournament/news.html` displays published announcements and match reports.

Polls and news are managed through the Supabase SQL Editor / Table Editor by the trusted owner. There is intentionally no public browser publishing interface. To create a poll, insert one row into `arena_polls` with `is_open=false`, then add at least two `arena_poll_options` rows. Set `is_open=true` only after checking the question and options. To publish news, insert into `arena_news` with a unique slug, title, summary, body, and `is_published=false`; set `published_at=now()` and `is_published=true` when ready. Close polls by setting `is_open=false`. Do not grant public insert/update access to these tables.

## 7. Current deployment status

This branch contains source files only. The SQL migration has not been run, Edge Functions have not been deployed, Resend secrets have not been configured, and the live GitHub Pages site has not been changed. Those steps require a separate reviewed deployment.
