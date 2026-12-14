# Arena authenticated authorization tests

These browser tests are intentionally manual-only and staging-only. They do not run on pull requests, pushes, or the scheduled public smoke test. Both scripts refuse the production Reevyexe domain and verify that the staging site's configured Supabase URL matches `ARENA_STAGING_SUPABASE_URL`.

## Prepare disposable accounts

1. Create and email-verify a dedicated disposable Arena player account whose exact display name begins with `ARENA QA DISPOSABLE `.
2. Keep this target separate from all real tournament participants.
3. Configure the GitHub Actions repository secrets below. Never put passwords in chat, source files, workflow inputs, or logs.

| Secret | Purpose |
| --- | --- |
| `ARENA_DISPOSABLE_TARGET_NAME` | Exact display name of the disposable target |
| `ARENA_STAGING_SUPABASE_URL` | Exact Supabase URL for the staging project configured in the staging site |
| `ARENA_OWNER_TEST_EMAIL` | Owner account email used by the destructive owner-removal test |
| `ARENA_OWNER_TEST_PASSWORD` | Owner account password used only for sign-in and recent-auth confirmation |
| `ARENA_ORDINARY_TEST_EMAIL` | Dedicated verified non-owner account |
| `ARENA_ORDINARY_TEST_PASSWORD` | Ordinary test account password |

## Run the owner-removal test

In GitHub Actions, manually run **Arena live browser smoke tests**, supply the HTTPS staging site URL in `base_url`, and enable only `run_disposable_owner_removal`.

This test signs in as the owner, verifies the configured identity, confirms the exact disposable target, performs the owner-only removal flow, reloads Community to confirm the target is gone, and signs out. It permanently deletes the configured disposable target. Do not enable it unless the target is disposable.

## Run the ordinary-account denial test

Manually run **Arena live browser smoke tests**, supply the HTTPS staging site URL in `base_url`, and enable only `run_ordinary_removal_denial`.

This test signs in as the ordinary account, verifies that it has no owner role, confirms the owner-only control is absent, directly attempts the admin deletion action, requires HTTP 403, reloads Community, and confirms the target remains. It does not perform a delete.

## Safety rules

- Both inputs default to false.
- Both tests require the exact `ARENA QA DISPOSABLE ` display-name prefix.
- The ordinary-account test aborts if its configured account has the owner role.
- Use separate owner and ordinary test accounts; neither should be the disposable target.
- Never configure real participants as the target.
- The owner test is destructive; the ordinary-account test is denial-only.
