# Historical pre-ledger bootstrap

`20261210010000_create_player_cards_catalog.sql` was executed before the current Supabase migration ledger recorded the applied chain. It is retained only because the later historical `expand_player_cards_full_source_data_and_current_eligibility` migration assumes the table exists when reconstructing the old schema.

The player-card catalogue was retired from production by `tournament/migrations/20261214192639_retire_unused_player_cards_catalog.sql`. Do not apply this bootstrap file to the existing production database. Include it only when reconstructing the historical schema from before the retirement migration, followed by the tracked expansion and retirement migrations.
