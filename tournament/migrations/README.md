# Arena migration history and replay safety

Last reconciled: 2026-12-14.

## Production ledger reconciliation

The live Supabase migration ledger contains 66 applied entries. The current repository contains 56 Arena SQL files:

- 55 source files now match an applied ledger version and name exactly.
- 11 applied entries predate the tracked migration source in this repository and have no corresponding SQL file here.
- One SQL file, `20261210010000_create_player_cards_catalog.sql`, has no matching entry in the live ledger. It is retained as historical context because a later card-schema expansion migration assumes that table exists; it is not part of the curated migration test chain.

The 11 applied entries with unavailable source SQL are:

| Applied version | Recorded migration name |
|---|---|
| `20261209203341` | `reevyexe_arena_player_registration` |
| `20261209233949` | `arena_schedule_player_profiles_champion` |
| `20261209234100` | `arena_auto_champion_on_completion` |
| `20261209234119` | `avoid_champion_without_confirmed_matches` |
| `20261209235548` | `arena_social_connections_and_player_directory` |
| `20261209235718` | `include_waitlisted_arena_members_in_social_directory` |
| `20261209235735` | `allow_waitlisted_members_to_connect` |
| `20261209235741` | `bind_rivalry_creation_to_exact_friend_pair` |
| `20261209235948` | `grant_safe_player_directory_reads_and_friend_request_responses` |
| `20261210035150` | `add_player_tactical_profiles` |
| `20261210035248` | `seed_default_player_tactical_profiles` |

Do not create empty placeholder migrations for these entries. That would make the ledger appear complete while leaving the schema unreproducible. Recover the original SQL from the historical backup/repository before claiming a full from-zero replay.

## Safe testing

The local and CI migration runners use an explicit, ordered 13-migration allowlist, not every SQL file in this directory. The 68-assertion pgTAP suite is a synthetic-baseline integration test, not proof that all 66 historical migrations can be replayed from an empty database. Capacity and Instagram registration also have dedicated PostgreSQL 17 integration tests.

Do not run every file in this directory against production with `supabase db push`. Use the reviewed migration runner and the exact allowlist until the missing historical SQL has been recovered.

## Future migration naming

When a migration is applied through the Supabase project tooling, record the exact version and migration name returned by the live ledger. The committed SQL filename must use that exact version/name pair. The static workflow checks that the local and CI allowlists stay synchronized.
