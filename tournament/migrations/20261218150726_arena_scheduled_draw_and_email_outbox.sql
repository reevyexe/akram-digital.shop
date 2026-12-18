-- Scheduled Arena draw at 22:00 Africa/Algiers after the 16th eligible registration.
CREATE EXTENSION IF NOT EXISTS pg_net WITH SCHEMA extensions;
ALTER TABLE public.tournaments ADD COLUMN IF NOT EXISTS draw_scheduled_at timestamptz;

CREATE TABLE IF NOT EXISTS public.arena_draw_email_outbox (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
 user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
 recipient_email text NOT NULL,event_type text NOT NULL DEFAULT 'group_draw_published',
 subject text NOT NULL,html_body text NOT NULL,
 status text NOT NULL DEFAULT 'pending' CHECK(status IN ('pending','sent','failed')),
 attempts integer NOT NULL DEFAULT 0 CHECK(attempts>=0),next_attempt_at timestamptz NOT NULL DEFAULT now(),
 provider_id text,last_error text,created_at timestamptz NOT NULL DEFAULT now(),sent_at timestamptz,
 UNIQUE(tournament_id,user_id,event_type)
);
ALTER TABLE public.arena_draw_email_outbox ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.arena_draw_email_outbox FROM anon,authenticated;
GRANT ALL ON public.arena_draw_email_outbox TO service_role;
CREATE INDEX IF NOT EXISTS arena_draw_email_outbox_due_idx ON public.arena_draw_email_outbox(status,next_attempt_at) WHERE status='pending';

CREATE TABLE IF NOT EXISTS public.arena_automation_log (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),tournament_id uuid REFERENCES public.tournaments(id) ON DELETE SET NULL,
 task text NOT NULL,status text NOT NULL CHECK(status IN ('success','retry','failed','info')),
 attempt integer NOT NULL DEFAULT 1,details jsonb NOT NULL DEFAULT '{}'::jsonb,created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.arena_automation_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.arena_automation_log FROM anon,authenticated;
GRANT ALL ON public.arena_automation_log TO service_role;
CREATE INDEX IF NOT EXISTS arena_automation_log_tournament_idx ON public.arena_automation_log(tournament_id,created_at DESC);

CREATE OR REPLACE FUNCTION private.close_registration_when_full()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE capacity integer; current_status text; current_rules_version text; registered_count integer;
 closed_at timestamptz; local_now timestamp; local_draw timestamp; scheduled_draw timestamptz;
BEGIN
 IF NEW.status NOT IN ('registered','active') THEN RETURN NEW; END IF;
 SELECT t.max_players,t.status,t.rules_version INTO capacity,current_status,current_rules_version
 FROM public.tournaments t WHERE t.id=NEW.tournament_id FOR UPDATE;
 IF capacity IS NULL OR current_status<>'registration_open' THEN RETURN NEW; END IF;
 SELECT count(*)::integer INTO registered_count FROM public.players p
 WHERE p.tournament_id=NEW.tournament_id AND p.status IN ('registered','active');
 IF registered_count<capacity THEN RETURN NEW; END IF;
 IF capacity=16 AND EXISTS (
  SELECT 1 FROM public.players p WHERE p.tournament_id=NEW.tournament_id AND p.status IN ('registered','active')
   AND (p.email_verified IS NOT TRUE OR p.club_id IS NULL OR p.instagram_url IS NULL OR btrim(p.instagram_url)=''
    OR p.rules_accepted_at IS NULL OR p.rules_version IS DISTINCT FROM current_rules_version OR p.is_banned IS TRUE)
 ) THEN
  RAISE EXCEPTION 'Draw blocked: every registered participant must have a verified email, selected club, Instagram URL and current rules acceptance.' USING ERRCODE='23514';
 END IF;
 closed_at:=clock_timestamp();local_now:=closed_at AT TIME ZONE 'Africa/Algiers';
 local_draw:=date_trunc('day',local_now)+interval '22 hours';
 IF local_now>=local_draw THEN local_draw:=local_draw+interval '1 day'; END IF;
 scheduled_draw:=local_draw AT TIME ZONE 'Africa/Algiers';
 UPDATE public.tournaments SET status='registration_closed',
  registration_closed_at=coalesce(registration_closed_at,closed_at),draw_scheduled_at=scheduled_draw,timezone='Africa/Algiers'
 WHERE id=NEW.tournament_id AND status='registration_open';
 RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.generate_arena_group_draw(p_admin_id uuid,p_tournament_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE t public.tournaments%ROWTYPE;player_ids uuid[];group_ids uuid[]:=ARRAY[]::uuid[];
 group_names text[]:=ARRAY['Group A','Group B','Group C','Group D'];
 i integer;j integer;k integer;fixture_count integer:=0;gid uuid;p1 uuid;p2 uuid;
 p1_name text;p2_name text;p1_team text;p2_team text;
BEGIN
 IF NOT EXISTS(SELECT 1 FROM public.tournament_admins WHERE user_id=p_admin_id AND role='owner') THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;
 SELECT * INTO t FROM public.tournaments WHERE id=p_tournament_id FOR UPDATE;
 IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','Tournament not found.'); END IF;
 IF t.status NOT IN ('registration_closed','in_progress') THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','Registration must be closed before the draw.');
 END IF;
 IF t.draw_scheduled_at IS NULL OR t.draw_scheduled_at>clock_timestamp() THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','The group draw is scheduled for 22:00 Algeria time. It is not due yet.','draw_scheduled_at',t.draw_scheduled_at);
 END IF;
 IF EXISTS(SELECT 1 FROM public.groups WHERE tournament_id=t.id) OR EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=t.id) THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','A draw or fixtures already exist. The draw is locked.');
 END IF;
 SELECT array_agg(p.id ORDER BY random()) INTO player_ids FROM public.players p
 WHERE p.tournament_id=t.id AND p.status IN ('registered','active') AND p.email_verified IS TRUE
  AND p.club_id IS NOT NULL AND p.instagram_url IS NOT NULL AND btrim(p.instagram_url)<>''
  AND p.rules_accepted_at IS NOT NULL AND p.rules_version IS NOT DISTINCT FROM t.rules_version
  AND coalesce(p.is_banned,false)=false;
 IF coalesce(array_length(player_ids,1),0)<>16 THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','Exactly 16 eligible players are required. Every player must have verified email, base team, Instagram and current rules acceptance.',
   'eligible_players',coalesce(array_length(player_ids,1),0),'required_players',16);
 END IF;
 FOR i IN 1..4 LOOP INSERT INTO public.groups(tournament_id,name) VALUES(t.id,group_names[i]) RETURNING id INTO gid;group_ids:=array_append(group_ids,gid);END LOOP;
 FOR i IN 1..16 LOOP UPDATE public.players SET group_id=group_ids[((i-1)/4)+1] WHERE id=player_ids[i] AND tournament_id=t.id;END LOOP;
 FOR i IN 1..4 LOOP
  gid:=group_ids[i];
  FOR j IN 1..4 LOOP
   p1:=player_ids[((i-1)*4)+j];
   SELECT display_name,base_team_name INTO p1_name,p1_team FROM public.arena_player_directory WHERE id=p1;
   FOR k IN (j+1)..4 LOOP
    p2:=player_ids[((i-1)*4)+k];
    SELECT display_name,base_team_name INTO p2_name,p2_team FROM public.arena_player_directory WHERE id=p2;
    INSERT INTO public.matches(tournament_id,group_id,player_1,player_2,player_1_name_snapshot,player_2_name_snapshot,
      player_1_base_team_snapshot,player_2_base_team_snapshot,status,stage,match_number)
    VALUES(t.id,gid,p1,p2,p1_name,p2_name,p1_team,p2_team,'scheduled','group',fixture_count+1);
    fixture_count:=fixture_count+1;
   END LOOP;
  END LOOP;
 END LOOP;
 UPDATE public.tournaments SET draw_at=clock_timestamp(),registration_closed_at=coalesce(registration_closed_at,clock_timestamp()),timezone='Africa/Algiers' WHERE id=t.id;
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'generate_group_draw','tournament',t.id,jsonb_build_object('groups',group_names,'players',16,'group_fixtures',fixture_count,'draw_locked',true));
 INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
 SELECT p.id,'group_draw_published','The Arena group draw is ready',
  'Your group and group-stage fixtures are now available. Open the fixtures page to see your opponents.',
  '/tournament/fixtures.html',t.id FROM public.players p WHERE p.tournament_id=t.id AND p.status IN ('registered','active');
 RETURN jsonb_build_object('success',true,'tournament_id',t.id,'groups',to_jsonb(group_names),'players',16,'group_fixtures',fixture_count,'draw_locked',true);
END;
$function$;
REVOKE ALL ON FUNCTION public.generate_arena_group_draw(uuid,uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.generate_arena_group_draw(uuid,uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.validate_arena_worker_token(p_token text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path TO ''
AS $function$
 SELECT EXISTS(SELECT 1 FROM vault.decrypted_secrets WHERE name='arena_draw_worker_token' AND decrypted_secret=p_token);
$function$;
REVOKE ALL ON FUNCTION public.validate_arena_worker_token(text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.validate_arena_worker_token(text) TO service_role;

DO $vault$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM vault.decrypted_secrets WHERE name='arena_draw_worker_token') THEN
  PERFORM vault.create_secret(encode(gen_random_bytes(48),'hex'),'arena_draw_worker_token',
   'Private authentication token for the scheduled Arena draw worker',NULL);
 END IF;
END;
$vault$;

DO $cron$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM cron.job WHERE jobname='arena-draw-worker') THEN
  PERFORM cron.schedule('arena-draw-worker','* * * * *',$job$
   SELECT net.http_post(
    url := 'https://pwghpvhuyxjfwvudvbwp.supabase.co/functions/v1/arena-draw-worker',
    headers := jsonb_build_object('Content-Type','application/json',
      'x-arena-worker-token',(SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name='arena_draw_worker_token')),
    body := jsonb_build_object('source','pg_cron')
   );
  $job$);
 END IF;
END;
$cron$;
