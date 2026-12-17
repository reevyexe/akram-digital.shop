-- Synthetic, data-free PostgreSQL 17 baseline for the pending Arena migration chain.
-- This is deliberately NOT a production dump and contains no production records,
-- credentials, secrets, or private schema snapshot. It models only the pre-chain
-- contracts required by the seven migrations and their 41 pgTAP assertions.

CREATE SCHEMA IF NOT EXISTS extensions;
CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS storage;
CREATE SCHEMA IF NOT EXISTS private;

DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN BYPASSRLS; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='supabase_auth_admin') THEN CREATE ROLE supabase_auth_admin NOLOGIN BYPASSRLS; END IF;
END;
$roles$;

GRANT USAGE ON SCHEMA public, auth, storage, private, extensions TO anon, authenticated, service_role, supabase_auth_admin;
GRANT CREATE ON SCHEMA public TO postgres;

CREATE TABLE auth.users (
  id uuid PRIMARY KEY,
  email text UNIQUE,
  email_confirmed_at timestamptz
);

CREATE TABLE auth.sessions (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz,
  not_after timestamptz
);

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql STABLE
AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid;
$$;

CREATE OR REPLACE FUNCTION auth.jwt()
RETURNS jsonb
LANGUAGE sql STABLE
AS $$
  SELECT coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb, '{}'::jsonb);
$$;

GRANT EXECUTE ON FUNCTION auth.uid(), auth.jwt() TO PUBLIC;

CREATE TABLE storage.buckets (
  id text PRIMARY KEY,
  name text NOT NULL,
  public boolean NOT NULL DEFAULT false,
  file_size_limit bigint,
  allowed_mime_types text[]
);

CREATE TABLE storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text NOT NULL REFERENCES storage.buckets(id),
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO authenticated, service_role;
GRANT SELECT ON storage.buckets TO anon, authenticated, service_role;

CREATE TABLE public.tournaments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  status text NOT NULL DEFAULT 'draft',
  max_players integer NOT NULL DEFAULT 16,
  created_at timestamptz NOT NULL DEFAULT now(),
  starts_on date,
  champion_player_id uuid,
  completed_at timestamptz,
  registration_closed_at timestamptz,
  draw_at timestamptz,
  scheduled_start_at timestamptz,
  champion_player_id_archived uuid,
  timezone text NOT NULL DEFAULT 'Africa/Algiers',
  rules_version text NOT NULL DEFAULT 'arena-season-1-v1'
);

CREATE TABLE public.clubs (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL,
  region text NOT NULL,
  country text NOT NULL,
  sort_order integer NOT NULL,
  is_reserved boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.clubs ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.players (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  email text NOT NULL,
  email_verified boolean NOT NULL DEFAULT false,
  display_name text NOT NULL DEFAULT 'Arena Player',
  club_id uuid REFERENCES public.clubs(id),
  group_id uuid REFERENCES public.groups(id),
  status text NOT NULL DEFAULT 'registered',
  created_at timestamptz NOT NULL DEFAULT now(),
  instagram_url text,
  availability_status text NOT NULL DEFAULT 'available',
  rules_accepted_at timestamptz,
  rules_version text,
  warning_count smallint NOT NULL DEFAULT 0,
  inactive_match_count smallint NOT NULL DEFAULT 0,
  is_banned boolean NOT NULL DEFAULT false,
  banned_at timestamptz,
  ban_reason text
);
ALTER TABLE public.players ENABLE ROW LEVEL SECURITY;

CREATE TABLE public.player_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  preferred_club_id uuid REFERENCES public.clubs(id),
  favorite_player_name text,
  favorite_card_type text,
  favorite_overall smallint,
  favorite_card_url text,
  favorite_card_source text NOT NULL DEFAULT 'PESDB community database',
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.player_profiles ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.player_profiles TO anon, authenticated;
GRANT INSERT, UPDATE ON public.player_profiles TO authenticated;
CREATE POLICY "Public can read player profiles"
ON public.player_profiles FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Players can insert own profile"
ON public.player_profiles FOR INSERT TO authenticated
WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY "Players can update own profile"
ON public.player_profiles FOR UPDATE TO authenticated
USING (user_id = (SELECT auth.uid()))
WITH CHECK (user_id = (SELECT auth.uid()));

CREATE TABLE public.player_tactical_profiles (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  formation text NOT NULL DEFAULT '4-1-2-3',
  positions jsonb NOT NULL DEFAULT '[]'::jsonb,
  tactics jsonb NOT NULL DEFAULT '{}'::jsonb,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.player_tactical_profiles ENABLE ROW LEVEL SECURITY;
GRANT SELECT ON public.player_tactical_profiles TO anon, authenticated;
GRANT INSERT, UPDATE ON public.player_tactical_profiles TO authenticated;
CREATE POLICY "Public can read player tactical profiles"
  ON public.player_tactical_profiles FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "Players can insert own tactical profile"
  ON public.player_tactical_profiles FOR INSERT TO authenticated
  WITH CHECK (user_id = (SELECT auth.uid()));
CREATE POLICY "Players can update own tactical profile"
  ON public.player_tactical_profiles FOR UPDATE TO authenticated
  USING (user_id = (SELECT auth.uid()))
  WITH CHECK (user_id = (SELECT auth.uid()));

CREATE TABLE public.tournament_admins (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.tournament_admins ENABLE ROW LEVEL SECURITY;

-- Pre-existing Instagram visibility helpers. The forward migration replaces
-- the visibility rule while preserving the active-session requirement.
CREATE OR REPLACE FUNCTION private.is_arena_admin()
RETURNS boolean
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_admins a
    WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'
  );
$function$;

-- The production aggregate helper is part of the pre-chain schema. Keep a
-- data-free SECURITY DEFINER stub here so the reviewed grant migration can
-- replay and the test suite can assert its privilege boundary.
CREATE OR REPLACE FUNCTION private.community_poll_result_counts()
RETURNS TABLE(poll_id uuid, option_id uuid, vote_count integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
  SELECT NULL::uuid, NULL::uuid, 0::integer WHERE false;
$function$;
REVOKE ALL ON FUNCTION private.community_poll_result_counts() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.community_poll_result_counts() TO authenticated, service_role;


CREATE OR REPLACE FUNCTION private.visible_instagram_url(p_user_id uuid)
RETURNS text
LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO ''
AS $function$
  SELECT target.instagram_url
  FROM public.players target
  WHERE target.id = p_user_id
    AND EXISTS (
      SELECT 1 FROM public.players viewer
      WHERE viewer.id = (SELECT auth.uid())
        AND viewer.is_banned IS FALSE
        AND (viewer.id = target.id OR viewer.status = 'active')
    );
$function$;

CREATE TABLE public.matches (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  tournament_id uuid NOT NULL REFERENCES public.tournaments(id) ON DELETE CASCADE,
  group_id uuid REFERENCES public.groups(id),
  player_1 uuid REFERENCES public.players(id) ON DELETE SET NULL,
  player_2 uuid REFERENCES public.players(id) ON DELETE SET NULL,
  score_1 integer,
  score_2 integer,
  status text NOT NULL DEFAULT 'scheduled',
  reported_by uuid,
  scheduled_at timestamptz,
  confirmed_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  stage text NOT NULL DEFAULT 'group',
  match_number integer,
  preparation_started_at timestamptz,
  result_deadline_at timestamptz,
  screenshot_submitted_at timestamptz,
  next_fixture_due_at timestamptz,
  reminder_sent_at timestamptz,
  no_show_checked_at timestamptz,
  winner_player_id uuid REFERENCES public.players(id) ON DELETE SET NULL,
  player_1_archived_id uuid,
  player_2_archived_id uuid,
  winner_player_id_archived uuid,
  player_1_name_snapshot text,
  player_2_name_snapshot text,
  player_1_base_team_snapshot text,
  player_2_base_team_snapshot text,
  is_surrender boolean NOT NULL DEFAULT false,
  no_show_resolution text
);
ALTER TABLE public.matches ENABLE ROW LEVEL SECURITY;


CREATE TABLE public.match_reports (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  match_id uuid NOT NULL REFERENCES public.matches(id) ON DELETE CASCADE,
  submitted_by uuid REFERENCES public.players(id) ON DELETE SET NULL,
  proposed_score_1 integer NOT NULL,
  proposed_score_2 integer NOT NULL,
  notes text,
  status text NOT NULL DEFAULT 'pending',
  reviewed_by uuid,
  created_at timestamptz NOT NULL DEFAULT now(),
  reviewed_at timestamptz,
  proposed_winner_player_id uuid,
  screenshot_path text,
  submitted_at timestamptz NOT NULL DEFAULT now(),
  ai_review_status text NOT NULL DEFAULT 'not_configured',
  ai_review_notes text,
  CONSTRAINT match_reports_match_id_submitted_by_key UNIQUE (match_id, submitted_by)
);
ALTER TABLE public.match_reports ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE ON public.match_reports TO authenticated;

CREATE TABLE public.match_attendance (
  match_id uuid NOT NULL REFERENCES public.matches(id) ON DELETE CASCADE,
  player_id uuid NOT NULL REFERENCES public.players(id) ON DELETE CASCADE,
  checked_in_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (match_id, player_id)
);

CREATE TABLE public.archived_players (
  id uuid PRIMARY KEY,
  tournament_id uuid,
  group_id uuid,
  display_name text NOT NULL,
  base_team_name text,
  status text NOT NULL DEFAULT 'withdrawn',
  created_at timestamptz,
  archived_at timestamptz NOT NULL DEFAULT now(),
  archive_reason text NOT NULL DEFAULT 'account_deleted'
);

-- Production-equivalent standings projection used by bracket advancement.
CREATE OR REPLACE VIEW public.arena_group_standings WITH (security_invoker=true) AS
WITH sides AS (
  SELECT m.group_id,COALESCE(m.player_1,m.player_1_archived_id) AS player_id,
         m.score_1 AS gf,m.score_2 AS ga,
         COALESCE(m.winner_player_id,m.winner_player_id_archived) AS winner_id,
         m.no_show_resolution
  FROM public.matches m
  WHERE m.stage='group' AND m.status='confirmed' AND m.group_id IS NOT NULL
  UNION ALL
  SELECT m.group_id,COALESCE(m.player_2,m.player_2_archived_id) AS player_id,
         m.score_2 AS gf,m.score_1 AS ga,
         COALESCE(m.winner_player_id,m.winner_player_id_archived) AS winner_id,
         m.no_show_resolution
  FROM public.matches m
  WHERE m.stage='group' AND m.status='confirmed' AND m.group_id IS NOT NULL
), participants AS (
  SELECT p.tournament_id,p.group_id,p.id,p.display_name,p.status
  FROM public.players p
  UNION ALL
  SELECT a.tournament_id,a.group_id,a.id,a.display_name,a.status
  FROM public.archived_players a
)
SELECT p.tournament_id,p.group_id,g.name AS group_name,p.id AS player_id,
       p.display_name,p.status,
       count(s.player_id) FILTER (WHERE s.no_show_resolution IS DISTINCT FROM 'both_absent')::integer AS played,
       count(*) FILTER (WHERE s.no_show_resolution IS DISTINCT FROM 'both_absent'
         AND (s.winner_id=p.id OR s.winner_id IS NULL AND s.gf>s.ga))::integer AS wins,
       count(*) FILTER (WHERE s.no_show_resolution IS DISTINCT FROM 'both_absent'
         AND s.winner_id IS NULL AND s.gf=s.ga)::integer AS draws,
       count(*) FILTER (WHERE s.no_show_resolution IS DISTINCT FROM 'both_absent'
         AND (s.winner_id IS NOT NULL AND s.winner_id<>p.id OR s.winner_id IS NULL AND s.gf<s.ga))::integer AS losses,
       COALESCE(sum(s.gf),0)::integer AS goals_for,
       COALESCE(sum(s.ga),0)::integer AS goals_against,
       (COALESCE(sum(s.gf),0)-COALESCE(sum(s.ga),0))::integer AS goal_difference,
       COALESCE(sum(CASE
         WHEN s.winner_id=p.id THEN 3
         WHEN s.winner_id IS NULL AND s.no_show_resolution IS DISTINCT FROM 'both_absent' AND s.gf=s.ga THEN 1
         WHEN s.winner_id IS NULL AND s.no_show_resolution IS DISTINCT FROM 'both_absent' AND s.gf>s.ga THEN 3
         ELSE 0 END),0)::integer AS points
FROM participants p
JOIN public.groups g ON g.id=p.group_id
LEFT JOIN sides s ON s.player_id=p.id AND s.group_id=p.group_id
GROUP BY p.tournament_id,p.group_id,g.name,p.id,p.display_name,p.status;


CREATE TABLE public.match_result_audit (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  match_id uuid NOT NULL,
  admin_user_id uuid NOT NULL,
  old_score_1 integer,
  old_score_2 integer,
  new_score_1 integer NOT NULL,
  new_score_2 integer NOT NULL,
  reason text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.arena_notifications (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  event_type text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  href text,
  reference_id uuid,
  read_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.admin_inbox (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  category text NOT NULL,
  title text NOT NULL,
  body text NOT NULL,
  reference_id uuid,
  status text NOT NULL DEFAULT 'open',
  created_at timestamptz NOT NULL DEFAULT now(),
  resolved_at timestamptz,
  resolved_by uuid
);

-- Existing pre-chain trigger functions and triggers that later migrations replace.
-- Supabase's pre-existing DDL event trigger is part of the baseline contract.
-- The first pending migration replaces this function while retaining the trigger.
CREATE OR REPLACE FUNCTION public.rls_auto_enable()
RETURNS event_trigger
LANGUAGE plpgsql
AS $rls_stub$
BEGIN
  NULL;
END;
$rls_stub$;

CREATE EVENT TRIGGER ensure_rls
ON ddl_command_end
EXECUTE FUNCTION public.rls_auto_enable();

CREATE OR REPLACE FUNCTION public.sync_club_reservation()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

CREATE TRIGGER players_sync_club_reservation
AFTER INSERT OR DELETE OR UPDATE OF club_id, status ON public.players
FOR EACH ROW EXECUTE FUNCTION public.sync_club_reservation();

-- Preserve the current full-capacity group draw. The unapproved ten-day scheduling rule is intentionally absent.
CREATE OR REPLACE FUNCTION private.close_registration_when_full()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  capacity integer;
  current_status text;
  registered_count integer;
  player_ids uuid[];
  new_group_id uuid;
  group_index integer;
  player_index integer;
  group_names text[] := array['Group A','Group B','Group C','Group D'];
begin
  if new.status not in ('registered','active') then
    return new;
  end if;

  select t.max_players,t.status into capacity,current_status
  from public.tournaments t
  where t.id = new.tournament_id
  for update;

  if capacity is null or current_status <> 'registration_open' then
    return new;
  end if;

  select count(*) into registered_count
  from public.players p
  where p.tournament_id = new.tournament_id
    and p.status in ('registered','active');

  if registered_count < capacity then
    return new;
  end if;

  update public.tournaments
  set status = 'registration_closed',
      registration_closed_at = coalesce(registration_closed_at,now())
  where id = new.tournament_id and status = 'registration_open';

  -- The first Arena tournament is a 16-player competition: draw once, then lock groups.
  if capacity = 16
     and not exists (select 1 from public.groups g where g.tournament_id = new.tournament_id) then
    select array_agg(p.id order by random()) into player_ids
    from public.players p
    where p.tournament_id = new.tournament_id
      and p.status in ('registered','active');

    if coalesce(cardinality(player_ids),0) = 16 then
      for group_index in 1..4 loop
        insert into public.groups(tournament_id,name)
        values (new.tournament_id,group_names[group_index])
        returning id into new_group_id;

        for player_index in ((group_index - 1) * 4 + 1)..(group_index * 4) loop
          update public.players
          set group_id = new_group_id
          where id = player_ids[player_index];
        end loop;
      end loop;

      insert into public.matches(tournament_id,group_id,player_1,player_2,stage,match_number,status,
                                 player_1_base_team_snapshot,player_2_base_team_snapshot)
      select new.tournament_id,pairs.group_id,pairs.player_1,pairs.player_2,'group',pairs.match_number,'scheduled',
             c1.name,c2.name
      from (
        select g.id as group_id,p1.id as player_1,p2.id as player_2,
               row_number() over (partition by g.id order by random())::integer as match_number
        from public.groups g
        join public.players p1 on p1.group_id = g.id
        join public.players p2 on p2.group_id = g.id and p1.id < p2.id
        where g.tournament_id = new.tournament_id
      ) pairs
      join public.players p1 on p1.id=pairs.player_1
      join public.players p2 on p2.id=pairs.player_2
      left join public.clubs c1 on c1.id=p1.club_id
      left join public.clubs c2 on c2.id=p2.club_id;

      update public.tournaments
      set draw_at = coalesce(draw_at,now())
      where id = new.tournament_id;
    end if;
  end if;

  return new;
end;
$function$;

CREATE TRIGGER players_close_registration_when_full
AFTER INSERT OR UPDATE OF status ON public.players
FOR EACH ROW EXECUTE FUNCTION private.close_registration_when_full();


CREATE OR REPLACE FUNCTION private.advance_arena_bracket(p_tournament_id uuid)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $arena_bracket$
DECLARE
  stage_count integer;
  all_confirmed boolean;
  group_size integer;
  tie_count integer;
  group_index integer;
  group_names text[] := ARRAY['Group A','Group B','Group C','Group D'];
  qualifiers jsonb := '{}'::jsonb;
  first_id uuid;
  second_id uuid;
  first_archived uuid;
  second_archived uuid;
begin
  select count(*),coalesce(bool_and(status='confirmed'),false)
  INTO stage_count,all_confirmed
  FROM public.matches
  WHERE tournament_id=p_tournament_id AND stage='group';

  IF stage_count=24 AND all_confirmed
     AND NOT EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=p_tournament_id AND stage='quarter_final') THEN
    FOR group_index IN 1..4 LOOP
      SELECT count(*) INTO group_size
      FROM public.arena_group_standings
      WHERE tournament_id=p_tournament_id AND group_name=group_names[group_index]
        AND status IN ('registered','active','waitlisted');

      SELECT count(*) INTO tie_count
      FROM (
        SELECT rank() OVER(ORDER BY points DESC,goal_difference DESC,goals_for DESC) AS qualification_rank,
               count(*) OVER(PARTITION BY points,goal_difference,goals_for) AS tied_count
        FROM public.arena_group_standings
        WHERE tournament_id=p_tournament_id AND group_name=group_names[group_index]
          AND status IN ('registered','active','waitlisted')
      ) ranked
      WHERE qualification_rank<=2 AND tied_count>1;

      IF group_size<2 OR tie_count>0 THEN
        IF NOT EXISTS(
          SELECT 1 FROM public.admin_inbox
          WHERE category='system' AND status='open'
            AND reference_id=p_tournament_id AND title='Group qualification needs review'
        ) THEN
          INSERT INTO public.admin_inbox(category,title,body,reference_id)
          VALUES('system','Group qualification needs review',
            group_names[group_index]||' has too few eligible players or a tie affecting the top-two positions. Review the standings before creating the quarter-finals.',
            p_tournament_id);
        END IF;
        RETURN;
      END IF;

      SELECT player_id INTO first_id
      FROM public.arena_group_standings
      WHERE tournament_id=p_tournament_id AND group_name=group_names[group_index]
        AND status IN ('registered','active','waitlisted')
      ORDER BY points DESC,goal_difference DESC,goals_for DESC,player_id LIMIT 1;

      SELECT player_id INTO second_id
      FROM public.arena_group_standings
      WHERE tournament_id=p_tournament_id AND group_name=group_names[group_index]
        AND status IN ('registered','active','waitlisted')
      ORDER BY points DESC,goal_difference DESC,goals_for DESC,player_id OFFSET 1 LIMIT 1;

      qualifiers:=qualifiers||jsonb_build_object(group_names[group_index],
        jsonb_build_object('first',first_id,'second',second_id));
    END LOOP;

    INSERT INTO public.matches(
      tournament_id,player_1,player_2,stage,match_number,status,
      player_1_name_snapshot,player_2_name_snapshot,
      player_1_base_team_snapshot,player_2_base_team_snapshot
    )
    VALUES
      (p_tournament_id,(qualifiers->'Group A'->>'first')::uuid,(qualifiers->'Group B'->>'second')::uuid,'quarter_final',1,'scheduled',
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group A'->>'first')::uuid),
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group B'->>'second')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group A'->>'first')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group B'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group B'->>'first')::uuid,(qualifiers->'Group A'->>'second')::uuid,'quarter_final',2,'scheduled',
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group B'->>'first')::uuid),
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group A'->>'second')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group B'->>'first')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group A'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group C'->>'first')::uuid,(qualifiers->'Group D'->>'second')::uuid,'quarter_final',3,'scheduled',
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group C'->>'first')::uuid),
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group D'->>'second')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group C'->>'first')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group D'->>'second')::uuid)),
      (p_tournament_id,(qualifiers->'Group D'->>'first')::uuid,(qualifiers->'Group C'->>'second')::uuid,'quarter_final',4,'scheduled',
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group D'->>'first')::uuid),
       (SELECT p.display_name FROM public.players p WHERE p.id=(qualifiers->'Group C'->>'second')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group D'->>'first')::uuid),
       (SELECT c.name FROM public.players p LEFT JOIN public.clubs c ON c.id=p.club_id WHERE p.id=(qualifiers->'Group C'->>'second')::uuid))
    ON CONFLICT DO NOTHING;
  END IF;

  SELECT count(*),coalesce(bool_and(status='confirmed'
    AND coalesce(winner_player_id,winner_player_id_archived) IS NOT NULL),false)
  INTO stage_count,all_confirmed
  FROM public.matches WHERE tournament_id=p_tournament_id AND stage='quarter_final';

  IF stage_count=4 AND all_confirmed
     AND NOT EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=p_tournament_id AND stage='semi_final') THEN
    WITH pairs AS (
      SELECT 1 AS match_number,a.winner_player_id AS p1,b.winner_player_id AS p2,
             a.winner_player_id_archived AS a1,b.winner_player_id_archived AS a2
      FROM public.matches a JOIN public.matches b
        ON b.tournament_id=a.tournament_id AND b.stage='quarter_final' AND b.match_number=2
      WHERE a.tournament_id=p_tournament_id AND a.stage='quarter_final' AND a.match_number=1
      UNION ALL
      SELECT 2,a.winner_player_id,b.winner_player_id,a.winner_player_id_archived,b.winner_player_id_archived
      FROM public.matches a JOIN public.matches b
        ON b.tournament_id=a.tournament_id AND b.stage='quarter_final' AND b.match_number=4
      WHERE a.tournament_id=p_tournament_id AND a.stage='quarter_final' AND a.match_number=3
    )
    INSERT INTO public.matches(
      tournament_id,player_1,player_2,player_1_archived_id,player_2_archived_id,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot,
      stage,match_number,status
    )
    SELECT p_tournament_id,p.p1,p.p2,p.a1,p.a2,
      coalesce(active1.display_name,archived1.display_name),coalesce(active2.display_name,archived2.display_name),
      coalesce(club1.name,archived1.base_team_name),coalesce(club2.name,archived2.base_team_name),
      'semi_final',p.match_number,'scheduled'
    FROM pairs p
    LEFT JOIN public.players active1 ON active1.id=p.p1
    LEFT JOIN public.archived_players archived1 ON archived1.id=p.a1
    LEFT JOIN public.clubs club1 ON club1.id=active1.club_id
    LEFT JOIN public.players active2 ON active2.id=p.p2
    LEFT JOIN public.archived_players archived2 ON archived2.id=p.a2
    LEFT JOIN public.clubs club2 ON club2.id=active2.club_id
    ON CONFLICT DO NOTHING;
  END IF;

  SELECT count(*),coalesce(bool_and(status='confirmed'
    AND coalesce(winner_player_id,winner_player_id_archived) IS NOT NULL),false)
  INTO stage_count,all_confirmed
  FROM public.matches WHERE tournament_id=p_tournament_id AND stage='semi_final';

  IF stage_count=2 AND all_confirmed
     AND NOT EXISTS(SELECT 1 FROM public.matches WHERE tournament_id=p_tournament_id AND stage='final') THEN
    INSERT INTO public.matches(
      tournament_id,player_1,player_2,player_1_archived_id,player_2_archived_id,
      player_1_name_snapshot,player_2_name_snapshot,player_1_base_team_snapshot,player_2_base_team_snapshot,
      stage,match_number,status
    )
    SELECT p_tournament_id,a.winner_player_id,b.winner_player_id,a.winner_player_id_archived,b.winner_player_id_archived,
      coalesce(active1.display_name,archived1.display_name),coalesce(active2.display_name,archived2.display_name),
      coalesce(club1.name,archived1.base_team_name),coalesce(club2.name,archived2.base_team_name),
      'final',1,'scheduled'
    FROM public.matches a JOIN public.matches b
      ON b.tournament_id=a.tournament_id AND b.stage='semi_final' AND b.match_number=2
    LEFT JOIN public.players active1 ON active1.id=a.winner_player_id
    LEFT JOIN public.archived_players archived1 ON archived1.id=a.winner_player_id_archived
    LEFT JOIN public.clubs club1 ON club1.id=active1.club_id
    LEFT JOIN public.players active2 ON active2.id=b.winner_player_id
    LEFT JOIN public.archived_players archived2 ON archived2.id=b.winner_player_id_archived
    LEFT JOIN public.clubs club2 ON club2.id=active2.club_id
    WHERE a.tournament_id=p_tournament_id AND a.stage='semi_final' AND a.match_number=1
    ON CONFLICT DO NOTHING;
  END IF;

  SELECT winner_player_id,winner_player_id_archived INTO first_id,second_archived
  FROM public.matches
  WHERE tournament_id=p_tournament_id AND stage='final' AND status='confirmed'
    AND coalesce(winner_player_id,winner_player_id_archived) IS NOT NULL
  LIMIT 1;

  IF first_id IS NOT NULL OR second_archived IS NOT NULL THEN
    UPDATE public.tournaments
    SET status='completed',champion_player_id=first_id,champion_player_id_archived=second_archived,
        completed_at=coalesce(completed_at,now())
    WHERE id=p_tournament_id;
  END IF;
END;
$arena_bracket$;


CREATE OR REPLACE FUNCTION private.process_arena_schedule()
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  tournament record;
BEGIN
  FOR tournament IN SELECT id FROM public.tournaments LOOP
    perform private.advance_arena_bracket(tournament.id);
    if exists (select 1 from public.matches m where m.tournament_id=tournament.id and m.status='reported') then
      NULL;
    end if;
  END LOOP;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_transition_match(
  p_match_id uuid,
  p_transition text,
  p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
AS $$
DECLARE
  m public.matches%ROWTYPE;
  t timestamptz := statement_timestamp();
  no_show text := p_payload->>'no_show_resolution';
BEGIN
  SELECT * INTO m FROM public.matches WHERE id = p_match_id;
  UPDATE public.matches m
  SET no_show_resolution=coalesce(no_show,'admin_decision'),
   next_fixture_due_at=t+interval '12 hours' WHERE id=m.id;
  RETURN jsonb_build_object('ok', true);
END;
$$;

-- Preserve player identity and historical match attribution using the repository's
-- actual pre-chain account-deletion trigger implementation.
CREATE OR REPLACE FUNCTION private.archive_player_before_delete()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  team_name text;
  system_admin uuid;
  affected record;
BEGIN
  SELECT c.name INTO team_name FROM public.clubs c WHERE c.id=OLD.club_id;
  SELECT user_id INTO system_admin FROM public.tournament_admins WHERE role='owner' ORDER BY created_at LIMIT 1;

  INSERT INTO public.archived_players(id,tournament_id,group_id,display_name,base_team_name,status,created_at,archive_reason)
  VALUES(OLD.id,OLD.tournament_id,OLD.group_id,OLD.display_name,team_name,'withdrawn',OLD.created_at,'account_deleted')
  ON CONFLICT(id) DO NOTHING;

  UPDATE public.tournaments SET champion_player_id_archived=OLD.id WHERE champion_player_id=OLD.id;

  UPDATE public.matches
  SET player_1_archived_id=CASE WHEN player_1=OLD.id THEN OLD.id ELSE player_1_archived_id END,
      player_2_archived_id=CASE WHEN player_2=OLD.id THEN OLD.id ELSE player_2_archived_id END,
      winner_player_id_archived=CASE WHEN winner_player_id=OLD.id THEN OLD.id ELSE winner_player_id_archived END,
      player_1_name_snapshot=CASE WHEN player_1=OLD.id THEN OLD.display_name ELSE player_1_name_snapshot END,
      player_2_name_snapshot=CASE WHEN player_2=OLD.id THEN OLD.display_name ELSE player_2_name_snapshot END,
      player_1_base_team_snapshot=CASE WHEN player_1=OLD.id THEN team_name ELSE player_1_base_team_snapshot END,
      player_2_base_team_snapshot=CASE WHEN player_2=OLD.id THEN team_name ELSE player_2_base_team_snapshot END
  WHERE player_1=OLD.id OR player_2=OLD.id OR winner_player_id=OLD.id;

  -- Scheduled fixtures become a 3-0 surrender win for the remaining player.
  FOR affected IN
    SELECT m.id,m.player_1,m.player_2
    FROM public.matches m
    WHERE m.status='scheduled' AND (m.player_1=OLD.id OR m.player_2=OLD.id)
  LOOP
    IF affected.player_1=OLD.id AND affected.player_2 IS NOT NULL THEN
      UPDATE public.matches SET score_1=0,score_2=3,status='confirmed',confirmed_at=now(),
        winner_player_id=affected.player_2,is_surrender=true,no_show_resolution='player_1_surrender',
        no_show_checked_at=now(),next_fixture_due_at=now()+interval '12 hours'
      WHERE id=affected.id;
      INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
      VALUES(affected.player_2,'surrender_win','3–0 surrender win','Your opponent account was removed by an administrator. This fixture was recorded as a 3–0 surrender win.','/tournament/fixtures.html',affected.id);
      IF system_admin IS NOT NULL THEN
        INSERT INTO public.match_result_audit(match_id,admin_user_id,new_score_1,new_score_2,reason)
        VALUES(affected.id,system_admin,0,3,'Automatic 3–0 surrender after administrator-approved account deletion.');
      END IF;
    ELSIF affected.player_2=OLD.id AND affected.player_1 IS NOT NULL THEN
      UPDATE public.matches SET score_1=3,score_2=0,status='confirmed',confirmed_at=now(),
        winner_player_id=affected.player_1,is_surrender=true,no_show_resolution='player_2_surrender',
        no_show_checked_at=now(),next_fixture_due_at=now()+interval '12 hours'
      WHERE id=affected.id;
      INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
      VALUES(affected.player_1,'surrender_win','3–0 surrender win','Your opponent account was removed by an administrator. This fixture was recorded as a 3–0 surrender win.','/tournament/fixtures.html',affected.id);
      IF system_admin IS NOT NULL THEN
        INSERT INTO public.match_result_audit(match_id,admin_user_id,new_score_1,new_score_2,reason)
        VALUES(affected.id,system_admin,3,0,'Automatic 3–0 surrender after administrator-approved account deletion.');
      END IF;
    ELSE
      UPDATE public.matches SET status='cancelled',no_show_resolution='both_absent',no_show_checked_at=now()
      WHERE id=affected.id;
      INSERT INTO public.admin_inbox(category,title,body,reference_id)
      VALUES('inactivity','Deleted player left an unresolved fixture','A participant account was deleted and the other participant is unavailable. Review this fixture manually.',affected.id);
    END IF;
  END LOOP;
  RETURN OLD;
END;
$$;

CREATE TRIGGER players_archive_before_delete
BEFORE DELETE ON public.players
FOR EACH ROW EXECUTE FUNCTION private.archive_player_before_delete();

-- Placeholder signature so the later production migration can replace it
-- in the same way it does against an existing database function.
CREATE OR REPLACE FUNCTION public.complete_arena_player_registration_details(
  p_club_id uuid,
  p_instagram_url text,
  p_accept_current_rules boolean,
  p_availability_status text
)
RETURNS jsonb
LANGUAGE sql
AS $registration_completion_stub$
  SELECT '{}'::jsonb;
$registration_completion_stub$;

GRANT SELECT ON public.clubs TO anon, authenticated, service_role;
GRANT SELECT ON public.players TO authenticated, service_role;
GRANT SELECT ON public.matches TO authenticated, service_role;
GRANT SELECT ON public.tournaments TO authenticated, service_role;
GRANT SELECT ON public.tournament_admins TO anon, authenticated, service_role;
GRANT SELECT ON public.archived_players TO authenticated, service_role;
GRANT SELECT ON public.match_attendance TO authenticated, service_role;
GRANT SELECT ON public.match_result_audit TO service_role;
GRANT SELECT ON public.arena_notifications TO authenticated, service_role;
GRANT SELECT ON public.admin_inbox TO authenticated, service_role;
GRANT USAGE ON SCHEMA public, auth, storage, private TO anon, authenticated, service_role, supabase_auth_admin;


-- Synthetic contract for the service-role-only function rate-limit counter cleanup.
CREATE TABLE public.function_rate_limits (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  action text NOT NULL,
  window_started_at timestamptz NOT NULL DEFAULT now(),
  request_count integer NOT NULL DEFAULT 0 CHECK (request_count >= 0),
  PRIMARY KEY (user_id, action)
);
ALTER TABLE public.function_rate_limits ENABLE ROW LEVEL SECURITY;
CREATE POLICY "deny client access to function rate limits"
  ON public.function_rate_limits
  FOR ALL TO anon, authenticated
  USING (false) WITH CHECK (false);
GRANT ALL ON public.function_rate_limits TO service_role;

CREATE OR REPLACE FUNCTION public.consume_function_rate_limit(
  p_user_id uuid,
  p_action text,
  p_max_requests integer,
  p_window_seconds integer
)
RETURNS boolean
LANGUAGE plpgsql
SET search_path TO 'public'
AS $rate_limit_stub$
DECLARE
  resulting_count integer;
BEGIN
  INSERT INTO public.function_rate_limits (user_id, action, window_started_at, request_count)
  VALUES (p_user_id, p_action, now(), 1)
  ON CONFLICT (user_id, action) DO UPDATE
  SET window_started_at = CASE
        WHEN now() - function_rate_limits.window_started_at >= make_interval(secs => p_window_seconds)
        THEN now() ELSE function_rate_limits.window_started_at END,
      request_count = CASE
        WHEN now() - function_rate_limits.window_started_at >= make_interval(secs => p_window_seconds)
        THEN 1 ELSE function_rate_limits.request_count + 1 END
  RETURNING request_count INTO resulting_count;

  RETURN resulting_count <= p_max_requests;
END;
$rate_limit_stub$;
REVOKE ALL ON FUNCTION public.consume_function_rate_limit(uuid,text,integer,integer) FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.consume_function_rate_limit(uuid,text,integer,integer) TO service_role;
