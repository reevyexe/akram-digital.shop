-- Owner-only Arena administration and RLS-safe public views.
-- The site owner remains the sole account allowed to administer Reevyexe Arena.

CREATE OR REPLACE FUNCTION private.is_arena_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_admins a
    WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'
  );
$function$;

CREATE OR REPLACE FUNCTION private.is_arena_staff()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT EXISTS (
    SELECT 1 FROM public.tournament_admins a
    WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'
  );
$function$;

DROP POLICY IF EXISTS "Arena admins can import card entries" ON public.player_cards;
CREATE POLICY "Arena owner can import card entries" ON public.player_cards
  FOR INSERT TO authenticated
  WITH CHECK (
    created_by = (SELECT auth.uid()) AND published = false
    AND EXISTS (SELECT 1 FROM public.tournament_admins a
      WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner')
  );

DROP POLICY IF EXISTS "Arena admins can publish card entries" ON public.player_cards;
CREATE POLICY "Arena owner can publish card entries" ON public.player_cards
  FOR UPDATE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.tournament_admins a
      WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'))
  WITH CHECK (EXISTS (SELECT 1 FROM public.tournament_admins a
      WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'));

DROP POLICY IF EXISTS "Arena admins can review card submissions" ON public.player_cards;
CREATE POLICY "Arena owner can review card submissions" ON public.player_cards
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.tournament_admins a
      WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'));

CREATE OR REPLACE FUNCTION public.create_default_player_tactical_profile()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO public.player_tactical_profiles (user_id)
  VALUES (NEW.id)
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$function$;
REVOKE ALL ON FUNCTION public.create_default_player_tactical_profile() FROM PUBLIC, anon, authenticated;

REVOKE SELECT ON TABLE public.archived_players FROM anon, authenticated;
GRANT SELECT (id, tournament_id, group_id, display_name, base_team_name, status)
  ON TABLE public.archived_players TO anon, authenticated;
DROP POLICY IF EXISTS "Public can read archived tournament identities" ON public.archived_players;
CREATE POLICY "Public can read archived tournament identities"
  ON public.archived_players FOR SELECT TO anon, authenticated USING (true);

CREATE OR REPLACE FUNCTION private.visible_instagram_url(p_user_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT p.instagram_url FROM public.players p
  WHERE p.id = p_user_id AND private.can_post();
$function$;
REVOKE ALL ON FUNCTION private.visible_instagram_url(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.visible_instagram_url(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION private.community_poll_result_counts()
RETURNS TABLE(poll_id uuid, option_id uuid, vote_count integer)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT v.poll_id, v.option_id, count(*)::integer
  FROM public.community_poll_votes v
  JOIN public.community_polls p ON p.id = v.poll_id
  WHERE NOT p.is_official OR p.published_at IS NOT NULL OR private.is_arena_admin()
  GROUP BY v.poll_id, v.option_id;
$function$;
REVOKE ALL ON FUNCTION private.community_poll_result_counts() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION private.community_poll_result_counts() TO anon, authenticated;

ALTER VIEW public.arena_group_standings SET (security_invoker = true);
ALTER VIEW public.player_tournament_stats SET (security_invoker = true);

CREATE OR REPLACE VIEW public.arena_player_directory
WITH (security_invoker = true)
AS
SELECT p.id, p.tournament_id, p.group_id, p.display_name, p.status, p.club_id,
       c.name AS base_team_name, private.visible_instagram_url(p.id) AS instagram_url,
       p.availability_status, false AS is_archived
FROM public.players p
LEFT JOIN public.clubs c ON c.id = p.club_id
UNION ALL
SELECT a.id, a.tournament_id, a.group_id, a.display_name, a.status,
       NULL::uuid AS club_id, a.base_team_name, NULL::text AS instagram_url,
       'unavailable'::text AS availability_status, true AS is_archived
FROM public.archived_players a;

CREATE OR REPLACE VIEW public.community_poll_results
WITH (security_invoker = true)
AS
SELECT poll_id, option_id, vote_count FROM private.community_poll_result_counts();
