-- Keep player and legacy profile creation in one transaction.
-- This function is invoked only by the trusted register-player Edge Function.
CREATE OR REPLACE FUNCTION public.register_arena_player_atomic(
  p_user_id uuid,
  p_tournament_id uuid,
  p_email text,
  p_display_name text,
  p_club_id uuid,
  p_instagram_url text,
  p_rules_version text
)
RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO 'pg_catalog', 'public'
AS $function$
DECLARE
  v_player public.players%rowtype;
BEGIN
  INSERT INTO public.players (
    id, tournament_id, email, email_verified, display_name, club_id,
    instagram_url, rules_accepted_at, rules_version, status
  )
  VALUES (
    p_user_id, p_tournament_id, p_email, true, p_display_name, p_club_id,
    p_instagram_url, now(), p_rules_version, 'registered'
  )
  RETURNING * INTO v_player;

  INSERT INTO public.player_profiles (user_id, preferred_club_id)
  VALUES (p_user_id, p_club_id)
  ON CONFLICT (user_id) DO UPDATE
    SET preferred_club_id = EXCLUDED.preferred_club_id;

  RETURN jsonb_build_object(
    'id', v_player.id,
    'display_name', v_player.display_name,
    'status', v_player.status,
    'tournament_id', v_player.tournament_id,
    'club_id', v_player.club_id,
    'instagram_url', v_player.instagram_url,
    'availability_status', v_player.availability_status
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.register_arena_player_atomic(uuid, uuid, text, text, uuid, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.register_arena_player_atomic(uuid, uuid, text, text, uuid, text, text)
  TO service_role;
