# Arena migration history and replay safety

Last reconciled: 2026-12-18.

## Production ledger reconciliation

The live Supabase migration ledger contains 90 applied entries. The repository contains exact version/name-matched SQL source for all 90 applied entries: 87 Arena migrations under tournament/migrations and three shared/shop migrations under supabase/migrations.

The 16-player draw now refuses to close registration if any registered or active player lacks a verified email, base club, Instagram URL, or acceptance of the current rules. Existing players can complete those details through the authenticated profile flow before the draw; the completion RPC locks the tournament before the player row, derives email verification from the confirmed Auth record, repairs the player verification flag, and refuses changes after groups or fixtures exist.

The registration completion implementation is stored in the private schema behind an authenticated invoker wrapper. The confirmed Auth email is the source of truth; the completion transaction repairs the mirrored player email flag when it saves the remaining registration details. The production ledger also contains the final wrapper restoration migration and the follow-up private-helper email-flag repair migration.

The old player-card catalogue was retired by `20261214192639_retire_unused_player_cards_catalog.sql`. Before retirement, the live table contained zero rows, no player profile referenced a favorite card, and no current frontend code referenced the catalogue. The migration refuses to run if card records or profile references exist; it then drops `public.player_cards` and `public.player_profiles.favorite_card_id`.

The original `20261210010000_create_player_cards_catalog.sql` file was not recorded in the live migration ledger. It is archived under `tournament/bootstrap/` because the later historical expansion migration assumes that table exists. It is only a pre-ledger reconstruction prerequisite; do not apply it to the existing production database.



The three shared/shop migration sources remain in supabase/migrations: 20261217001419_owner_portal_foundation.sql, 20261217013045_index_owner_products_partner_id.sql, and 20261217013132_drop_redundant_matches_group_id_index.sql. They are included in the live ledger count and were not moved or altered as part of the Arena work.

## Safe testing

The local migration runner uses an explicit, ordered 24-migration allowlist for the current reviewed chain. The 100-assertion pgTAP suite exercises that chain against a synthetic baseline, including a full 16-player group-to-final progression with a withdrawal. It is not proof that every historical migration has been replayed from an empty Supabase stack. Capacity, 22:00 quota scheduling, email outbox triggers, owner tie resolution, player-card retirement, and pending moderation visibility were additionally smoke-tested with rollback-only PostgreSQL transactions during this change.

Do not run every file in this directory against production with `supabase db push`. The live database already has its 87 applied migrations. Use the reviewed migration runner and the exact allowlist.

## Future migration naming

When a migration is applied through the Supabase project tooling, record the exact version and migration name returned by the live ledger. The committed SQL filename must use that exact version/name pair. The static workflow checks that the local and CI allowlists stay synchronized.

The tactical-profile visibility migration adds `is_public` with a default of `true`, preserving existing profile visibility. SELECT access is limited to public profiles or the authenticated profile owner; the existing restrictive active-session policy remains in force.


The 2026-12-18 production additions schedule the 16-player group draw for 22:00 Africa/Algiers (next day when quota is reached at or after 22:00), retain the 48-hour tournament-start delay, and replace immediate group generation with a locked scheduled worker. Draw, fixture-publication and six-hour reminder notifications enqueue private email jobs with retry tracking. Fixture publication uses deterministic stage/match ordering. Tied top-two group qualification can be resolved only by the owner, with the decision reason recorded in the audit log.

The final unused player-card profile columns were removed on 2026-12-18 after their existing values were preserved in the private, non-client-exposed `private.retired_player_profile_card_fields` archive. No public player-card table or profile card fields remain.

Community moderation now uses pending/visible/hidden states. New posts, replies and community polls remain hidden from other players until automated moderation clears them or an administrator reviews them. If the AI service is unavailable, content is retained in a pending state and a moderation inbox item is created; it is no longer deleted solely because moderation failed. Owner decisions restore visibility or hide/remove content as appropriate. Existing published content remains visible, and official owner-created polls are published as visible.
