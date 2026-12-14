CREATE OR REPLACE FUNCTION private.complete_arena_player_registration_details(p_club_id uuid, p_instagram_url text, p_accept_current_rules boolean, p_availability_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
  v_tournament_id uuid;
  v_tournament_status text;
  v_rules_version text;
  v_player_status text;
  v_group_id uuid;
  v_is_banned boolean;
  v_instagram_url text := pg_catalog.btrim(p_instagram_url);
BEGIN
  IF v_user_id IS NULL OR NOT private.has_active_session() THEN
    RAISE EXCEPTION 'An active authenticated session is required.'
      USING ERRCODE = '42501';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM auth.users u
    WHERE u.id = v_user_id
      AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Verify your email before completing registration.'
      USING ERRCODE = '42501';
  END IF;

  IF p_accept_current_rules IS DISTINCT FROM TRUE THEN
    RAISE EXCEPTION 'Read and accept the current tournament rules before completing registration.'
      USING ERRCODE = '23514';
  END IF;

  IF p_club_id IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.clubs c WHERE c.id = p_club_id
  ) THEN
    RAISE EXCEPTION 'Choose a valid base team.'
      USING ERRCODE = '23514';
  END IF;

  IF v_instagram_url IS NULL
     OR pg_catalog.length(v_instagram_url) > 300
     OR v_instagram_url !~* $regex$^https://(www\.)?instagram\.com/[A-Za-z0-9._]{1,30}/?(\?[A-Za-z0-9._~!$&'()*+,;=:@%/?-]*)?$$regex$ THEN
    RAISE EXCEPTION 'Enter a valid HTTPS Instagram profile URL.'
      USING ERRCODE = '23514';
  END IF;

  IF p_availability_status IS NULL
     OR p_availability_status NOT IN ('available','busy','unavailable') THEN
    RAISE EXCEPTION 'Choose a valid availability status.'
      USING ERRCODE = '23514';
  END IF;

  SELECT p.tournament_id
  INTO v_tournament_id
  FROM public.players p
  WHERE p.id = v_user_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Player profile not found.'
      USING ERRCODE = '42501';
  END IF;

  SELECT t.status,t.rules_version
  INTO v_tournament_status,v_rules_version
  FROM public.tournaments t
  WHERE t.id = v_tournament_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Tournament not found.'
      USING ERRCODE = '23514';
  END IF;

  SELECT p.status,p.group_id,p.is_banned
  INTO v_player_status,v_group_id,v_is_banned
  FROM public.players p
  WHERE p.id = v_user_id
    AND p.tournament_id = v_tournament_id
  FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Player profile not found.'
      USING ERRCODE = '42501';
  END IF;

  IF v_is_banned IS TRUE THEN
    RAISE EXCEPTION 'Banned players cannot complete registration details.'
      USING ERRCODE = '23514';
  END IF;

  IF v_tournament_status IS DISTINCT FROM 'registration_open'
     OR v_player_status NOT IN ('registered','active','waitlisted')
     OR v_group_id IS NOT NULL
     OR EXISTS (
       SELECT 1
       FROM public.matches m
       WHERE m.tournament_id = v_tournament_id
         AND (
           m.player_1 = v_user_id
           OR m.player_2 = v_user_id
           OR m.player_1_archived_id = v_user_id
           OR m.player_2_archived_id = v_user_id
         )
     ) THEN
    RAISE EXCEPTION 'Registration details can only be completed while registration is open and before the group draw.'
      USING ERRCODE = '23514';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM auth.users u
    WHERE u.id = v_user_id
      AND u.email_confirmed_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'Verify your email before completing registration.'
      USING ERRCODE = '42501';
  END IF;

  IF v_rules_version IS NULL OR pg_catalog.btrim(v_rules_version) = '' THEN
    RAISE EXCEPTION 'The current tournament rules version is not configured.'
      USING ERRCODE = '23514';
  END IF;

  UPDATE public.players
  SET email_verified = TRUE,
      club_id = p_club_id,
      instagram_url = v_instagram_url,
      rules_accepted_at = pg_catalog.clock_timestamp(),
      rules_version = v_rules_version,
      availability_status = p_availability_status
  WHERE id = v_user_id
    AND tournament_id = v_tournament_id;

  INSERT INTO public.player_profiles (user_id,preferred_club_id)
  VALUES (v_user_id,p_club_id)
  ON CONFLICT (user_id) DO UPDATE
    SET preferred_club_id = EXCLUDED.preferred_club_id,
        updated_at = pg_catalog.clock_timestamp();

  RETURN pg_catalog.jsonb_build_object(
    'success', true,
    'club_id', p_club_id,
    'instagram_url', v_instagram_url,
    'rules_version', v_rules_version,
    'availability_status', p_availability_status
  );
END;
$function$
;
REVOKE ALL ON FUNCTION private.complete_arena_player_registration_details(uuid,text,boolean,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.complete_arena_player_registration_details(uuid,text,boolean,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.complete_arena_player_registration_details(
  p_club_id uuid,
  p_instagram_url text,
  p_accept_current_rules boolean,
  p_availability_status text
)
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path TO ''
AS $function$
  SELECT private.complete_arena_player_registration_details($1,$2,$3,$4);
$function$;

REVOKE ALL ON FUNCTION public.complete_arena_player_registration_details(uuid,text,boolean,text) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.complete_arena_player_registration_details(uuid,text,boolean,text) TO authenticated;

CREATE OR REPLACE FUNCTION private.get_own_arena_registration_details()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
DECLARE
  v_user_id uuid := (SELECT auth.uid());
BEGIN
  IF v_user_id IS NULL OR NOT private.has_active_session() THEN
    RAISE EXCEPTION 'An active authenticated session is required.'
      USING ERRCODE = '42501';
  END IF;

  RETURN (
    SELECT pg_catalog.jsonb_build_object(
      'club_id',p.club_id,
      'instagram_url',p.instagram_url,
      'rules_accepted_at',p.rules_accepted_at,
      'rules_version',p.rules_version,
      'status',p.status,
      'group_id',p.group_id,
      'email_verified',p.email_verified,
      'is_banned',p.is_banned
    )
    FROM public.players p
    WHERE p.id = v_user_id
  );
END;
$function$
;
REVOKE ALL ON FUNCTION private.get_own_arena_registration_details() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION private.get_own_arena_registration_details() TO authenticated;

CREATE OR REPLACE FUNCTION public.get_own_arena_registration_details()
RETURNS jsonb
LANGUAGE sql
SECURITY INVOKER
SET search_path TO ''
AS $function$
  SELECT private.get_own_arena_registration_details();
$function$;

REVOKE ALL ON FUNCTION public.get_own_arena_registration_details() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.get_own_arena_registration_details() TO authenticated;

COMMENT ON FUNCTION private.get_own_arena_registration_details()
  IS 'Returns only the authenticated user own Arena registration details without exposing private player columns through direct table reads.';
COMMENT ON FUNCTION public.get_own_arena_registration_details()
  IS 'Authenticated invoker wrapper for reading the caller own Arena registration details.';
