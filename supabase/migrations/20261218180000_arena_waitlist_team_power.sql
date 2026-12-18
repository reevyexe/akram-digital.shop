-- Reevyexe Arena: waitlist intake, owner promotion and player team-power ratings.
ALTER TABLE public.players ADD COLUMN IF NOT EXISTS team_power integer;
ALTER TABLE public.archived_players ADD COLUMN IF NOT EXISTS team_power integer;
ALTER TABLE public.players DROP CONSTRAINT IF EXISTS players_team_power_range_check;
ALTER TABLE public.players ADD CONSTRAINT players_team_power_range_check CHECK (team_power IS NULL OR team_power BETWEEN 500 AND 5000) NOT VALID;
ALTER TABLE public.players VALIDATE CONSTRAINT players_team_power_range_check;

CREATE OR REPLACE VIEW public.arena_player_directory AS
 SELECT p.id,p.tournament_id,p.group_id,p.display_name,p.status,p.club_id,c.name AS base_team_name,
        private.visible_instagram_url(p.id) AS instagram_url,p.availability_status,false AS is_archived,p.team_power
 FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id
 UNION ALL
 SELECT a.id,a.tournament_id,a.group_id,a.display_name,a.status,NULL::uuid AS club_id,a.base_team_name,
        NULL::text AS instagram_url,'unavailable'::text AS availability_status,true AS is_archived,a.team_power
 FROM public.archived_players a;

CREATE OR REPLACE FUNCTION public.register_arena_player_atomic(
 p_user_id uuid,p_tournament_id uuid,p_email text,p_display_name text,p_club_id uuid,p_instagram_url text,p_rules_version text
) RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog','public' AS $function$
DECLARE v_player public.players%rowtype; v_tournament_status text; v_capacity integer; v_registered_count integer; v_initial_status text;
BEGIN
 IF p_instagram_url IS NULL OR btrim(p_instagram_url)='' THEN
  RAISE EXCEPTION 'A valid Instagram profile link is required.' USING ERRCODE='23514';
 END IF;
 SELECT t.status,t.max_players INTO v_tournament_status,v_capacity FROM public.tournaments t WHERE t.id=p_tournament_id FOR UPDATE;
 IF NOT FOUND OR v_capacity IS NULL OR v_capacity<1 THEN
  RAISE EXCEPTION 'The tournament is full or registration is closed.' USING ERRCODE='23514';
 END IF;
 SELECT count(*)::integer INTO v_registered_count FROM public.players p WHERE p.tournament_id=p_tournament_id AND p.status IN ('registered','active');
 IF v_tournament_status='registration_open' AND v_registered_count<v_capacity THEN v_initial_status:='registered';
 ELSIF v_tournament_status='registration_closed' AND NOT EXISTS(SELECT 1 FROM public.groups g WHERE g.tournament_id=p_tournament_id) THEN v_initial_status:='waitlisted';
 ELSE RAISE EXCEPTION 'Registration is closed and the waiting list is no longer accepting entries.' USING ERRCODE='23514';
 END IF;
 INSERT INTO public.players(id,tournament_id,email,email_verified,display_name,club_id,instagram_url,rules_accepted_at,rules_version,status)
 VALUES(p_user_id,p_tournament_id,p_email,true,p_display_name,p_club_id,p_instagram_url,now(),p_rules_version,v_initial_status) RETURNING * INTO v_player;
 INSERT INTO public.player_profiles(user_id,preferred_club_id) VALUES(p_user_id,p_club_id)
 ON CONFLICT(user_id) DO UPDATE SET preferred_club_id=EXCLUDED.preferred_club_id;
 RETURN jsonb_build_object('id',v_player.id,'display_name',v_player.display_name,'status',v_player.status,'tournament_id',v_player.tournament_id,
  'club_id',v_player.club_id,'instagram_url',v_player.instagram_url,'availability_status',v_player.availability_status,'team_power',v_player.team_power);
END;
$function$;

CREATE OR REPLACE FUNCTION public.enforce_tournament_capacity() RETURNS trigger LANGUAGE plpgsql SET search_path TO 'public' AS $function$
DECLARE configured_limit integer; tournament_status text; current_count integer;
BEGIN
 IF TG_OP='UPDATE' AND OLD.status='waitlisted' AND NEW.status IN ('registered','active') AND current_setting('app.arena_waitlist_promotion',true)='on' THEN
  SELECT max_players,status INTO configured_limit,tournament_status FROM public.tournaments WHERE id=NEW.tournament_id FOR UPDATE;
  IF tournament_status<>'registration_closed' OR EXISTS(SELECT 1 FROM public.groups WHERE tournament_id=NEW.tournament_id) THEN
   RAISE EXCEPTION 'Waitlist promotion is closed after the draw.' USING ERRCODE='23514';
  END IF;
  SELECT count(*) INTO current_count FROM public.players WHERE tournament_id=NEW.tournament_id AND status IN ('registered','active') AND id<>NEW.id;
  IF current_count>=configured_limit THEN RAISE EXCEPTION 'There is no open tournament place to promote this player.' USING ERRCODE='23514'; END IF;
  RETURN NEW;
 END IF;
 IF NEW.status NOT IN ('registered','active') THEN RETURN NEW; END IF;
 SELECT max_players,status INTO configured_limit,tournament_status FROM public.tournaments WHERE id=NEW.tournament_id FOR UPDATE;
 IF configured_limit IS NULL THEN RAISE EXCEPTION 'Tournament does not exist' USING ERRCODE='23503'; END IF;
 IF NEW.status='registered' THEN
  IF TG_OP='INSERT' THEN
   IF tournament_status<>'registration_open' THEN RAISE EXCEPTION 'Registration is closed' USING ERRCODE='23514'; END IF;
  ELSIF OLD.status NOT IN ('registered','active') OR OLD.tournament_id IS DISTINCT FROM NEW.tournament_id THEN
   IF tournament_status<>'registration_open' THEN RAISE EXCEPTION 'Registration is closed' USING ERRCODE='23514'; END IF;
  END IF;
 END IF;
 SELECT count(*) INTO current_count FROM public.players WHERE tournament_id=NEW.tournament_id AND status IN ('registered','active') AND id<>NEW.id;
 IF current_count>=configured_limit THEN RAISE EXCEPTION 'Tournament is full' USING ERRCODE='23514'; END IF;
 RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION private.enforce_registration_capacity() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE capacity integer; current_status text; registered_count integer;
BEGIN
 IF TG_OP='UPDATE' AND OLD.status='waitlisted' AND NEW.status IN ('registered','active') AND current_setting('app.arena_waitlist_promotion',true)='on' THEN
  SELECT t.max_players,t.status INTO capacity,current_status FROM public.tournaments t WHERE t.id=NEW.tournament_id FOR UPDATE;
  IF current_status<>'registration_closed' OR EXISTS(SELECT 1 FROM public.groups g WHERE g.tournament_id=NEW.tournament_id) THEN
   RAISE EXCEPTION 'Waitlist promotion is closed after the draw.' USING ERRCODE='23514';
  END IF;
  SELECT count(*) INTO registered_count FROM public.players p WHERE p.tournament_id=NEW.tournament_id AND p.status IN ('registered','active') AND p.id<>NEW.id;
  IF registered_count>=capacity THEN RAISE EXCEPTION 'There is no open tournament place to promote this player.' USING ERRCODE='23514'; END IF;
  RETURN NEW;
 END IF;
 IF NEW.status NOT IN ('registered','active') THEN RETURN NEW; END IF;
 SELECT t.max_players,t.status INTO capacity,current_status FROM public.tournaments t WHERE t.id=NEW.tournament_id FOR UPDATE;
 IF capacity IS NULL THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Tournament not found.'; END IF;
 IF TG_OP='UPDATE' AND OLD.status IN ('registered','active') THEN RETURN NEW; END IF;
 IF current_status<>'registration_open' THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Registration is closed.'; END IF;
 SELECT count(*) INTO registered_count FROM public.players p WHERE p.tournament_id=NEW.tournament_id AND p.status IN ('registered','active') AND (TG_OP='INSERT' OR p.id<>NEW.id);
 IF registered_count>=capacity THEN RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='The tournament has reached its player limit.'; END IF;
 RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.admin_promote_waitlisted_player(p_admin_id uuid,p_target_id uuid) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path TO '' AS $function$
DECLARE target public.players%rowtype; tournament_row public.tournaments%rowtype; current_count integer;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501'; END IF;
 SELECT * INTO target FROM public.players WHERE id=p_target_id FOR UPDATE;
 IF NOT FOUND OR target.status<>'waitlisted' OR target.is_banned THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','This player is not eligible for waitlist promotion.');
 END IF;
 SELECT * INTO tournament_row FROM public.tournaments WHERE id=target.tournament_id FOR UPDATE;
 IF tournament_row.status<>'registration_closed' OR EXISTS(SELECT 1 FROM public.groups WHERE tournament_id=target.tournament_id) THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','Waitlist promotion is only available before the group draw.');
 END IF;
 SELECT count(*) INTO current_count FROM public.players WHERE tournament_id=target.tournament_id AND status IN ('registered','active');
 IF current_count>=tournament_row.max_players THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','The tournament has no open place. A player must withdraw or be removed first.');
 END IF;
 PERFORM set_config('app.arena_waitlist_promotion','on',true);
 UPDATE public.players SET status='registered' WHERE id=p_target_id;
 PERFORM set_config('app.arena_waitlist_promotion','off',true);
 INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
 VALUES(p_target_id,'waitlist_promoted','You are in — Reevyexe Arena','A place has opened and you have been promoted from the waiting list. Your tournament place is confirmed.','/tournament/profile.html',p_target_id);
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'promote_waitlisted_player','player',p_target_id,jsonb_build_object('tournament_id',target.tournament_id,'queue_created_at',target.created_at));
 RETURN jsonb_build_object('success',true,'player_id',p_target_id,'status','registered');
EXCEPTION WHEN OTHERS THEN PERFORM set_config('app.arena_waitlist_promotion','off',true); RAISE;
END;
$function$;
REVOKE ALL ON FUNCTION public.admin_promote_waitlisted_player(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_promote_waitlisted_player(uuid,uuid) TO service_role;
