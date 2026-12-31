# Reevyexe Free-tier backup and recovery runbook

Last reviewed: 2026-12-17  
Scope: Reevyexe Store + Arena, Supabase project `pwghpvhuyxjfwvudvbwp`.

## Purpose and current status

This runbook defines a Free-tier, owner-operated backup process. It is a procedure, not evidence that a backup has already been taken or restored.

**Current status:** no verified full backup set and no full restore rehearsal. Do not describe Reevyexe as having a tested disaster-recovery plan until the checklist at the end is completed.

The current live Storage inventory was checked on 2026-12-17:

- Bucket: `arena-match-evidence`
- Visibility: private
- Maximum object size: 10 MiB
- Current object count: 0

The empty bucket means there are no current evidence files to copy. It does not remove the need to back up future screenshots.

## What must be preserved

| Component | Free-tier backup approach | Important limitation |
|---|---|---|
| PostgreSQL roles, schema and data | Supabase CLI exports three separate SQL files | CLI excludes managed schemas, including Auth and Storage. |
| Storage objects | Download objects separately from Storage; keep paths and metadata inventory | SQL dumps do not contain the binary files. |
| Storage bucket configuration | Record bucket name, privacy, size/MIME restrictions and policies; recreate deliberately during recovery | Managed Storage schema/configuration is not a normal application-schema dump. |
| Edge Function source | Keep the deployed source in this private/restricted GitHub repository | Source code alone does not preserve deployed secrets or project settings. |
| Edge Function secrets | Maintain a secure owner-only inventory of secret names and re-enter values from the original providers during recovery | Never put secret values in GitHub, this document, screenshots or chat. |
| Auth users and settings | Record provider configuration and recovery steps; plan for users to sign in again or reset passwords if needed | Do not assume a standard CLI dump is a complete managed-Auth backup. |
| DNS, domains, email, analytics and project settings | Maintain a configuration inventory, without secret values | These are not restored by a PostgreSQL dump. |
| GitHub Pages source and workflows | Git history and Actions workflows in this repository | Verify the production branch and deployment workflow separately. |

Supabase's CLI dump documentation states that its database dump excludes managed schemas such as `auth` and `storage`; the default dump also omits data and custom roles unless the relevant flags are used. Therefore, the three SQL exports below are not a complete project backup.

## 1. Prepare a private backup location

Use a private, encrypted destination that is not inside the GitHub repository and is not publicly shared. Prefer an encrypted external drive plus a second protected off-site copy. Do not use a public folder or commit backup files.

On Windows PowerShell, create a dated folder:

```powershell
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$backupRoot = Join-Path $env:USERPROFILE "Documents\Reevyexe-Backups"
$backupDir = Join-Path $backupRoot $stamp
New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
```

Confirm that the destination is private and has enough free space before exporting.

## 2. Export PostgreSQL roles, schema and data

Requirements:

- Supabase CLI installed and available in PowerShell.
- Docker Desktop running (the CLI runs `pg_dump` in a container).
- Access to the Supabase account and the database password.
- Run these commands from the repository's project directory, where the `supabase` folder and `config.toml` are present.

Use the CLI's browser login and project-link flow instead of putting the full database connection string in a command argument or a script:

```powershell
supabase --version
supabase login
supabase link --project-ref pwghpvhuyxjfwvudvbwp
```

Complete the browser sign-in. When `supabase link` prompts for the database password, enter it into the CLI prompt. The CLI documentation says the password is saved in native credential storage when available. Do not put it in a script, repository file, screenshot, public issue or chat. If the machine does not provide secure native credential storage, stop and use a trusted machine rather than saving the password in plaintext.

Confirm the linked project before exporting:

```powershell
supabase projects list
```

Check that the linked project is `pwghpvhuyxjfwvudvbwp` before proceeding. Do not run `db push`, `db reset --linked`, migrations or other write commands as part of this backup procedure.

Run the three read-only exports:

```powershell
supabase db dump --remote=pwghpvhuyxjfwvudvbwp -f (Join-Path $backupDir "roles.sql") --role-only
if ($LASTEXITCODE -ne 0) { throw "Roles export failed" }

supabase db dump --remote=pwghpvhuyxjfwvudvbwp -f (Join-Path $backupDir "schema.sql")
if ($LASTEXITCODE -ne 0) { throw "Schema export failed" }

supabase db dump --remote=pwghpvhuyxjfwvudvbwp -f (Join-Path $backupDir "data.sql") --use-copy --data-only
if ($LASTEXITCODE -ne 0) { throw "Data export failed" }
```

The `--remote` flag targets the project linked by the CLI. Use this current flag rather than the deprecated `--linked` alias. The CLI documentation confirms that `db dump` excludes managed schemas such as `auth` and `storage`; the default dump omits data and custom roles, which is why the separate role-only and data-only exports are required. These files are not a complete Supabase project backup.

Check that all three files exist and are non-empty:

```powershell
$files = @("roles.sql", "schema.sql", "data.sql") | ForEach-Object { Join-Path $backupDir $_ }
Get-Item $files | Select-Object Name, Length, LastWriteTime
if (($files | Where-Object { -not (Test-Path $_) -or (Get-Item $_).Length -eq 0 }).Count -gt 0) {
  throw "One or more database export files are missing or empty"
}
Get-FileHash $files -Algorithm SHA256 | Format-Table Path, Hash
```

Save the displayed SHA-256 hashes in the private backup inventory, not in a public repository. Before storing the exports, confirm the destination is encrypted (for example, a BitLocker-protected external drive). Do not assume an ordinary Documents folder is encrypted. Keep the three SQL files together and protect them as sensitive database exports.

A successful command is not a restore test.

## 3. Storage objects and bucket configuration

The live bucket inventory at the date above showed one private bucket, `arena-match-evidence`, with a 10 MiB object limit and zero objects.

For each future backup:

1. Open Supabase Dashboard → Storage → Files.
2. Select `arena-match-evidence`.
3. Download every object to a matching local folder, preserving its relative object path.
4. Record the bucket name, privacy, allowed MIME types, size limit, object count, object paths and export date in a manifest.
5. Compare the downloaded file count with the dashboard inventory. A mismatch means the Storage backup is incomplete.

For a large collection, use Supabase's documented S3-compatible Storage export route or a supported bulk-copy tool after checking the current CLI syntax. Do not assume the SQL dump includes object bytes. Do not enable S3 access or create new keys solely as part of this runbook without a separate security review.

When restoring, recreate the bucket as private and restore the object paths and restrictions before allowing Arena uploads. Recheck the bucket policies; do not make evidence public.

## 4. Auth, Edge Functions and project configuration

- The standard CLI database dump excludes managed Auth and Storage schemas. Do not claim that it preserves all user accounts, password credentials, sessions or Auth provider configuration.
- Record the enabled Auth providers, email confirmation behavior, redirect URLs and required site URLs without recording credentials.
- Assume users may need to authenticate again and use the supported password-reset flow after recovery. Do not promise password/session continuity.
- The Edge Function source is versioned under `supabase/functions/` in this repository. The active deployment inventory checked on 2026-12-17 contains: `arena-admin`, `arena-ai-review`, `manage-player-account`, `owner-console`, `register-player`, `submit-enquiry` and `verify-email`. Confirm this list against the live dashboard before a recovery.
- JWT verification is enabled for the six functions other than `submit-enquiry`; that endpoint has JWT verification disabled by design and performs its own origin, validation, honeypot and rate-limit checks. Preserve this distinction during redeployment; do not flip verification settings blindly.
- Keep an owner-only list of required secret *names* and the provider/source for each value. Source inspection on 2026-12-17 found these environment lookups across the deployed function source:
  - Secret values: `RESEND_API_KEY`, `OPENAI_API_KEY`, `SUPABASE_SERVICE_ROLE_KEY`.
  - Configuration / platform-provided values: `RESEND_FROM_EMAIL`, `ARENA_AI_MODEL`, `ARENA_ADMIN_EMAIL`, `SUPABASE_URL`, `SUPABASE_ANON_KEY`.
  - This is a source-code inventory, not proof that every variable is currently configured in the project. Confirm the live Edge Function Secrets page before recovery.
- Re-enter values securely from their original provider dashboards during recovery. Never export secret values into this repository.
- Record Resend/email sender configuration, Cloudflare DNS records, GitHub Pages custom-domain configuration, GA4 measurement ID, Supabase region, extensions, scheduled jobs, redirect URLs and other non-secret settings.
- Recreate and verify settings manually; database dumps do not restore project settings, deployed functions, secrets, DNS or external integrations.

## 5. Recovery rehearsal — do not use production

A restore rehearsal must use an isolated local/self-hosted Postgres environment or a separate disposable project, never the live Reevyexe database.

Before importing into the disposable target, inspect its default privileges. Supabase documents that a new project's default grants can add privileges beyond those represented in the dump, including for tables, functions and sequences. Reconcile the target's `pg_default_acl` entries and revoke inappropriate defaults for `anon` and `authenticated` under the correct object-owning role before restoring the schema. Do not assume the source dump alone neutralizes target defaults.

Use this order in the isolated target only: (1) prepare the disposable database and compatible roles, (2) restore `roles.sql`, (3) reconcile target default privileges, (4) restore `schema.sql`, (5) restore `data.sql`, (6) recreate managed Auth/Storage configuration and objects separately, and (7) verify grants, RLS, triggers, row counts and application behavior. Use a PostgreSQL client version compatible with the source server. Never point these restore steps at production.

The rehearsal is not complete until it demonstrates:

- Roles, schema and data imports complete without SQL errors.
- Key Arena tables, functions, triggers, RLS policies and grants exist.
- Representative row counts match the backup manifest.
- The private evidence bucket and its restrictions can be recreated.
- Storage objects can be restored and opened by an authorized test path only.
- Edge Functions can be redeployed with secrets configured separately.
- Auth recovery behavior is documented and tested with disposable accounts.
- Public shop and Arena pages, owner access and ordinary-member denial are verified.

The repository's synthetic PostgreSQL/pgTAP CI tests are useful migration checks, but they are not a full production backup restore. A full local Supabase stack may be resource-heavy on an older 8 GB machine; do not force a restore rehearsal on an unsuitable device. Use a genuinely isolated target and record any untested component as a recovery gap.

## 6. Backup cadence and retention

Until an automated, verified process exists:

- Take a fresh export before any production schema migration or major data change.
- Set a regular manual backup cadence and record the date, destination and result in the owner-only backup inventory.
- Keep at least one encrypted copy separate from the laptop.
- Periodically verify that files are readable and non-empty; only a restore rehearsal proves recoverability.
- Do not invent deletion periods for enquiries, match evidence, moderation, audit records or archived tournament history. Their retention rules need a separate policy based on operational, appeal and legal needs.

## Completion checklist

- [ ] Database roles, schema and data exports created successfully.
- [ ] Export files stored in an encrypted private location outside GitHub.
- [ ] Storage object inventory and separate file copy completed.
- [ ] Bucket configuration and policies recorded.
- [ ] Auth limitations and user reauthentication plan documented.
- [ ] Edge Function source and secret-name inventory checked.
- [ ] DNS, email, analytics and Supabase settings inventory checked.
- [ ] Isolated restore rehearsal completed.
- [ ] Restored Arena permissions and private evidence access verified.
- [ ] Backup date, restore date, gaps and operator recorded.

**Do not mark this runbook complete until the restore rehearsal and permission checks pass.**
