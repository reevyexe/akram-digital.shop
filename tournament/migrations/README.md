# Arena migration history and replay safety

Last reconciled production ledger: 2026-12-14. Test-chain notes updated: 2026-12-17.

## Production ledger reconciliation

The live Supabase migration ledger contains 77 applied entries. The repository contains exact version/name-matched SQL source for all 77 applied entries.

The 16-player draw now refuses to close registration if any registered or active player lacks a verified email, base club, Instagram URL, or acceptance of the current rules. Existing players can complete those details through the authenticated profile flow before the draw; the completion RPC locks the tournament before the player row, derives email verification from the confirmed Auth record, repairs the player verification flag, and refuses changes after groups or fixtures exist.

The registration completion implementation is stored in the private schema behind an authenticated invoker wrapper. The confirmed Auth email is the source of truth; the completion transaction repairs the mirrored player email flag when it saves the remaining registration details. The production ledger also contains the final wrapper restoration migration and the follow-up private-helper email-flag repair migration.

The old player-card catalogue was retired by `20261214192639_retire_unused_player_cards_catalog.sql`. Before retirement, the live table contained zero rows, no player profile referenced a favorite card, and no current frontend code referenced the catalogue. The migration refuses to run if card records or profile references exist; it then drops `public.player_cards` and `public.player_profiles.favorite_card_id`.

The original `20261210010000_create_player_cards_catalog.sql` file was not recorded in the live migration ledger. It is archived under `tournament/bootstrap/` because the later historical expansion migration assumes that table exists. It is only a pre-ledger reconstruction prerequisite; do not apply it to the existing production database.

## Safe testing

The local migration runner uses an explicit, ordered 25-migration allowlist for the current reviewed chain. The 106-assertion pgTAP suite exercises that chain against a synthetic baseline, including a full 16-player group-to-final progression with a withdrawal. It is not proof that every historical migration has been replayed from an empty Supabase stack. Capacity, quota scheduling, Instagram registration, and player-card retirement also have dedicated PostgreSQL integration tests.

Do not run every file in this directory against production with `supabase db push`. The live database already has its 77 applied migrations. Use the reviewed migration runner and the exact allowlist.

## Future migration naming

When a migration is applied through the Supabase project tooling, record the exact version and migration name returned by the live ledger. The committed SQL filename must use that exact version/name pair. The static workflow checks that the local and CI allowlists stay synchronized.

The tactical-profile visibility migration adds `is_public` with a default of `true`, preserving existing profile visibility. SELECT access is limited to public profiles or the authenticated profile owner; the existing restrictive active-session policy remains in force.

## Expired function rate-limit counters

The reviewed 2026-12-17 migration removes function rate-limit rows older than 24 hours whenever the account-management rate-limit RPC is called. The only live caller uses a 600-second window. This is bounded bookkeeping cleanup; it does not remove player, match, moderation, enquiry, audit, or evidence records. The migration-chain test verifies that stale counters are removed while active counters continue to increment and enforce their existing limit.
