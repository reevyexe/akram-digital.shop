CREATE OR REPLACE FUNCTION public.register_arena_player_atomic(
 p_user_id uuid,
 p_tournament_id uuid,
 p_email text,
 p_display_name text,
 p_club_id uuid,
 p_instagram_url text,
 p_rules_version text
) RETURNS jsonb
LANGUAGE plpgsql
SET search_path TO 'pg_catalog','public'
AS $function$
DECLARE
 v_player public.players%rowtype;
 v_tournament_status text;
 v_capacity integer;
 v_registered_count integer;
 v_initial_status text;
BEGIN
 IF p_instagram_url IS NULL OR btrim(p_instagram_url)='' THEN
  RAISE EXCEPTION 'A valid Instagram profile link is required.' USING ERRCODE='23514';
 END IF;

 SELECT t.status,t.max_players INTO v_tournament_status,v_capacity
 FROM public.tournaments t
 WHERE t.id=p_tournament_id
 FOR UPDATE;

 IF NOT FOUND OR v_capacity IS NULL OR v_capacity<1 THEN
  RAISE EXCEPTION 'The tournament is full or registration is closed.' USING ERRCODE='23514';
 END IF;

 SELECT count(*)::integer INTO v_registered_count
 FROM public.players p
 WHERE p.tournament_id=p_tournament_id
   AND p.status IN ('registered','active');

 IF v_tournament_status='registration_open' AND v_registered_count<v_capacity THEN
  v_initial_status:='registered';
 ELSIF v_tournament_status='registration_closed'
   AND v_registered_count>=v_capacity
   AND NOT EXISTS(SELECT 1 FROM public.groups g WHERE g.tournament_id=p_tournament_id) THEN
  v_initial_status:='waitlisted';
 ELSE
  RAISE EXCEPTION 'Registration is closed and the waiting list is only available after the quota is reached and before the group draw.' USING ERRCODE='23514';
 END IF;

 INSERT INTO public.players(
   id,tournament_id,email,email_verified,display_name,club_id,
   instagram_url,rules_accepted_at,rules_version,status
 )
 VALUES(
   p_user_id,p_tournament_id,p_email,true,p_display_name,p_club_id,
   p_instagram_url,now(),p_rules_version,v_initial_status
 )
 RETURNING * INTO v_player;

 INSERT INTO public.player_profiles(user_id,preferred_club_id)
 VALUES(p_user_id,p_club_id)
 ON CONFLICT(user_id) DO UPDATE SET preferred_club_id=EXCLUDED.preferred_club_id;

 RETURN jsonb_build_object(
   'id',v_player.id,
   'display_name',v_player.display_name,
   'status',v_player.status,
   'tournament_id',v_player.tournament_id,
   'club_id',v_player.club_id,
   'instagram_url',v_player.instagram_url,
   'availability_status',v_player.availability_status,
   'team_power',v_player.team_power
 );
END;
$function$;
