-- Serialize public Arena registrations against the tournament capacity.
-- The Edge Function's status check is only a friendly preflight; this RPC is
-- the authoritative check and must hold the tournament row lock through both
-- player and legacy-profile creation.
DO $registration_guard$
DECLARE
  v_function_oid oid := to_regprocedure('public.register_arena_player_atomic(uuid,uuid,text,text,uuid,text,text)');
  v_owner_oid oid;
  v_service_role_oid oid;
  v_security_definer boolean;
BEGIN
  IF v_function_oid IS NOT NULL THEN
    SELECT p.proowner, p.prosecdef
      INTO v_owner_oid, v_security_definer
    FROM pg_catalog.pg_proc p
    WHERE p.oid = v_function_oid;

    SELECT r.oid INTO v_service_role_oid
    FROM pg_catalog.pg_roles r
    WHERE r.rolname = 'service_role';

    IF v_owner_oid <> (SELECT r.oid FROM pg_catalog.pg_roles r WHERE r.rolname = current_user) THEN
      RAISE EXCEPTION 'Unexpected owner on register_arena_player_atomic(); refusing to replace it.';
    END IF;

    IF v_security_definer THEN
      RAISE EXCEPTION 'register_arena_player_atomic() must remain SECURITY INVOKER.';
    END IF;

    IF v_service_role_oid IS NULL OR EXISTS (
      SELECT 1
      FROM pg_catalog.pg_proc p
      CROSS JOIN LATERAL pg_catalog.aclexplode(
        coalesce(p.proacl, pg_catalog.acldefault('f', p.proowner))
      ) a
      WHERE p.oid = v_function_oid
        AND a.privilege_type = 'EXECUTE'
        AND a.grantee NOT IN (p.proowner, v_service_role_oid)
    ) THEN
      RAISE EXCEPTION 'Unexpected EXECUTE grants on register_arena_player_atomic(); refusing to replace it.';
    END IF;
  END IF;
END;
$registration_guard$;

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
  v_tournament_status text;
  v_capacity integer;
  v_registered_count integer;
BEGIN
  -- Serialize registrations for this tournament. The lock is held until the
  -- player and profile rows commit, so the next caller observes the new count
  -- and the trigger's registration-closed status.
  SELECT t.status, t.max_players
    INTO v_tournament_status, v_capacity
  FROM public.tournaments t
  WHERE t.id = p_tournament_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'The tournament is full or registration is closed.'
      USING ERRCODE = '23514';
  END IF;

  IF v_tournament_status IS DISTINCT FROM 'registration_open' OR v_capacity IS NULL OR v_capacity < 1 THEN
    RAISE EXCEPTION 'The tournament is full or registration is closed.'
      USING ERRCODE = '23514';
  END IF;

  SELECT count(*)::integer
    INTO v_registered_count
  FROM public.players p
  WHERE p.tournament_id = p_tournament_id
    AND p.status IN ('registered','active');

  IF v_registered_count >= v_capacity THEN
    RAISE EXCEPTION 'The tournament is full or registration is closed.'
      USING ERRCODE = '23514';
  END IF;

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
