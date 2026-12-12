# Reevyexe Arena: Local database testing

This workflow tests Arena SQL migrations on an isolated Supabase stack running on your computer. It keeps schema replay separate from the live project and does not apply migrations to production.

## Safety boundaries

- The production project is used only to export a **schema-only** snapshot. The dump command does not export table data by default.
- The snapshot stays in `.local/`, which is git-ignored. Never commit or upload it.
- The test script copies the snapshot and only the migration files you select into a temporary Supabase workspace.
- That workspace has no linked-project metadata. The script runs `supabase start`, the default local `supabase db reset`, `supabase test db` for the 43 pgTAP smoke checks, and finally `supabase stop --no-backup` to remove disposable test database volumes; it never runs `db push`, `db reset --linked`, `apply_migration`, or any production write.
- Do not put production users, match evidence, secrets, API keys, or database passwords into test fixtures.

## One-time setup (Windows)

1. Install and start [Docker Desktop](https://www.docker.com/products/docker-desktop/).
2. Install the [Supabase CLI](https://supabase.com/docs/guides/local-development/cli/getting-started).
3. From the repository root, check whether `supabase/config.toml` exists. The repository's current tracked `supabase/` directory contains Edge Functions but may not contain a local CLI config. If the config is missing, initialize it with `supabase init`; if it already exists, preserve it and do not overwrite it.

   The config contains local service settings, not production credentials. Do not add linked-project credentials or production secrets to it.

4. Authenticate and link the CLI to the Arena project so the schema-only dump can be read:

   ```powershell
   supabase login
   supabase link --project-ref <your-project-ref>
   ```

   You will need your Supabase database password locally. Do not paste it into chat or commit it.

5. Create a private local snapshot directory and export only the application schemas:

   ```powershell
   New-Item -ItemType Directory -Force .local | Out-Null
   supabase db dump --linked --schema public,private -f .local/arena-schema-baseline.sql
   ```

   `db dump` is schema-only by default and excludes Supabase-managed schemas such as Auth and Storage. This command reads the linked database; it does not apply migrations. Keep the snapshot local and refresh it when the production schema changes.

## Test the complete pending Arena migration chain

The combined review branch `test-arena-migrations-integrated` contains the nine pending SQL migrations in dependency order, plus this test script. Use it to test the complete chain together rather than testing dependent migrations separately.

```powershell
git fetch origin
git switch --track origin/test-arena-migrations-integrated

.\\scripts\\test-arena-migrations.ps1 -Migration @(
  "tournament/migrations/20261211000200_enforce_account_deletion_session_freshness.sql",
  "tournament/migrations/20261211000300_wait_for_no_show_review_before_bracket.sql",
  "tournament/migrations/20261211001000_add_ai_review_claim_lease.sql",
  "tournament/migrations/20261211001600_record_ai_evidence_consent.sql",
  "tournament/migrations/20261211001800_allow_cleanup_of_unlinked_match_evidence.sql",
  "tournament/migrations/20261211034500_serialize_arena_scheduler_per_tournament.sql",
  "tournament/migrations/20261211050000_schedule_tournaments_ten_days_after_registration.sql",
  "tournament/migrations/20261212010000_fix_player_delete_club_reservation_permissions.sql"
)
```

For an individual migration, pass its path with `-SkipSmokeTests`; this explicitly performs SQL replay only and does not run the 43-check suite:

```powershell
.\\scripts\\test-arena-migrations.ps1 -Migration "tournament/migrations/<migration-file>.sql" -SkipSmokeTests
```

The script creates a fresh, GUID-suffixed disposable workspace under `.local/arena-migration-test-*`; it refuses to reuse a path that already exists. Workspace preparation, stack shutdown, and cleanup are protected by nested `try/finally` blocks. Cleanup verifies the generated workspace name and `.local` parent before deleting only that run's workspace, including when setup or shutdown fails. It never recursively deletes the former shared `.local/arena-migration-test` path. The script applies the local schema baseline first and replays the selected migration(s) against a fresh local database. The complete nine-migration chain is required for the 43 schema/privilege, deletion-behavior and screenshot-submission smoke checks. Those checks do not replace application-level, concurrency, or multi-user behavior tests.

## Important limitations

- The snapshot includes `public` and `private`. Supabase's local stack supplies its own Auth and Storage schemas. If a migration depends on custom production triggers or policies inside managed schemas, those customizations must be captured and reviewed separately before claiming a complete integration test.
- This is a snapshot of the database at the time of export. Refresh it after production schema changes.
- The repository currently stores Arena migrations in `tournament/migrations/`, not the standard `supabase/migrations/` directory. The test script deliberately copies only the selected files into a temporary standard Supabase migration directory; it does not move or rewrite the repository's migration history.
- GitHub Actions also runs a separate, data-free synthetic PostgreSQL 17 baseline: it replays all nine pending migrations and executes the same 43 pgTAP assertions. The synthetic fixture models the pre-chain contracts required by those migrations and uses the repository's actual account-deletion trigger implementation. It contains no production rows, credentials, or private schema dump. At the time of this review, the live catalog has 28 public tables with RLS enabled, while the synthetic fixture defines 13 public tables; it therefore does not reproduce the complete production table set or every table-specific policy and ACL.
- The PostgreSQL CI also runs real overlapping scheduler and registration-capacity regressions. Three concurrent registration RPC calls against a two-player tournament must produce exactly two player/profile pairs and one SQLSTATE `23514` rejection; overlapping scheduler calls must publish one fixture and send exactly two participant notifications.
- The synthetic CI baseline is useful for deterministic SQL-chain regression coverage, but it is not a substitute for replay against the private schema-only snapshot. It cannot prove that every pre-chain object, policy, trigger, extension, or privilege in the live database matches the synthetic fixture.
- The private baseline remains local-only and must never be committed or uploaded. A green synthetic CI run must not be described as proof of private-baseline compatibility.

## Migration history boundary

At the time of this review, the live Supabase project reports 51 applied migration versions while the repository contains 50 SQL migration files. A direct comparison of 14-digit filename prefixes finds 29 exact version matches, 22 applied versions without a same-prefix repository file, and 21 repository migration files whose filename versions are absent from the applied history. These counts do not prove missing functionality: historical renames, consolidated migrations, and version reconciliation may explain some differences. The repository does not contain enough matching historical source to reconstruct the exact pre-chain schema from migration files alone. Some applied versions do not have a matching source file/version in the repository, and some repository files are not recorded under the same version/name in production.

This workflow therefore starts from a private schema-only snapshot of the current production schema and tests only the selected pending migrations on top of it. It is **not** a complete from-zero installation or an authoritative reconstruction of historical migration SQL. Do not use this workflow as permission to run `supabase db push` against production. Historical migration reconciliation remains separate work.

## References

- [Supabase local development workflow](https://supabase.com/docs/guides/local-development/cli-workflows)
- [Supabase `db dump` reference](https://supabase.com/docs/reference/cli/supabase-db-dump)
- [Supabase CLI setup](https://supabase.com/docs/guides/local-development/cli/getting-started)
