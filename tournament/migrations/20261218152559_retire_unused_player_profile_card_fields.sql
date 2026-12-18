-- Retire the last unused player-card profile fields after preserving them privately.
CREATE TABLE IF NOT EXISTS private.retired_player_profile_card_fields (
 user_id uuid PRIMARY KEY,
 favorite_card_type text,
 favorite_card_url text,
 favorite_card_source text,
 archived_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE private.retired_player_profile_card_fields ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON private.retired_player_profile_card_fields FROM PUBLIC,anon,authenticated;
GRANT ALL ON private.retired_player_profile_card_fields TO service_role;

INSERT INTO private.retired_player_profile_card_fields(user_id,favorite_card_type,favorite_card_url,favorite_card_source)
SELECT user_id,favorite_card_type,favorite_card_url,favorite_card_source
FROM public.player_profiles
WHERE favorite_card_type IS NOT NULL OR favorite_card_url IS NOT NULL OR favorite_card_source IS NOT NULL
ON CONFLICT(user_id) DO UPDATE SET
 favorite_card_type=EXCLUDED.favorite_card_type,
 favorite_card_url=EXCLUDED.favorite_card_url,
 favorite_card_source=EXCLUDED.favorite_card_source,
 archived_at=clock_timestamp();

ALTER TABLE public.player_profiles
 DROP COLUMN IF EXISTS favorite_card_type,
 DROP COLUMN IF EXISTS favorite_card_url,
 DROP COLUMN IF EXISTS favorite_card_source;
