# Arena migration history and replay safety

Last reconciled: 2026-12-14.

## Production ledger reconciliation

The live Supabase migration ledger contains 66 applied entries. The repository now contains source SQL for all 66 applied entries, each with an exact version/name match. One additional SQL file, `20261210010000_create_player_cards_catalog.sql`, is retained as an unrecorded pre-ledger bootstrap step because the later applied player-card expansion migration assumes that table exists.

The live `public.player_cards` table currently has zero rows, and no player profile references a favorite card. The current frontend does not use the card catalogue; it remains dormant for historical compatibility. Do not apply the unrecorded bootstrap file to the existing production database.

## Safe testing

The local and CI migration runners use an explicit, ordered 13-migration allowlist. The 68-assertion pgTAP suite is a synthetic-baseline integration test, not proof that every historical migration has been replayed from an empty Supabase stack. Capacity and Instagram registration also have dedicated PostgreSQL 17 integration tests.

Do not run every file in this directory against production with `supabase db push`. The live database already has its 66 applied migrations. Use the reviewed migration runner and the exact allowlist.

## Future migration naming

When a migration is applied through the Supabase project tooling, record the exact version and migration name returned by the live ledger. The committed SQL filename must use that exact version/name pair. The static workflow checks that the local and CI allowlists stay synchronized.
