
-- Consolidate overlapping permissive policies without broadening access.
-- Newsletters: one read rule, owner-only writes.
DROP POLICY IF EXISTS "admins manage newsletters" ON public.arena_newsletters;
DROP POLICY IF EXISTS "public can read published newsletters" ON public.arena_newsletters;
CREATE POLICY "read published newsletters or owner" ON public.arena_newsletters
  FOR SELECT TO anon, authenticated
  USING (published_at IS NOT NULL OR private.is_arena_admin());
CREATE POLICY "owner inserts newsletters" ON public.arena_newsletters
  FOR INSERT TO authenticated WITH CHECK (private.is_arena_admin());
CREATE POLICY "owner updates newsletters" ON public.arena_newsletters
  FOR UPDATE TO authenticated USING (private.is_arena_admin()) WITH CHECK (private.is_arena_admin());
CREATE POLICY "owner deletes newsletters" ON public.arena_newsletters
  FOR DELETE TO authenticated USING (private.is_arena_admin());

-- Poll options: public read remains public; writes remain poll-owner or Arena-owner only.
DROP POLICY IF EXISTS "poll owners and admins manage options" ON public.community_poll_options;
DROP POLICY IF EXISTS "public can read poll options" ON public.community_poll_options;
CREATE POLICY "public can read poll options" ON public.community_poll_options
  FOR SELECT TO anon, authenticated USING (true);
CREATE POLICY "poll owners or Arena owner insert options" ON public.community_poll_options
  FOR INSERT TO authenticated WITH CHECK (
    private.is_arena_admin() OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid()) AND NOT p.is_official
    )
  );
CREATE POLICY "poll owners or Arena owner update options" ON public.community_poll_options
  FOR UPDATE TO authenticated USING (
    private.is_arena_admin() OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid()) AND NOT p.is_official
    )
  ) WITH CHECK (
    private.is_arena_admin() OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid()) AND NOT p.is_official
    )
  );
CREATE POLICY "poll owners or Arena owner delete options" ON public.community_poll_options
  FOR DELETE TO authenticated USING (
    private.is_arena_admin() OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid()) AND NOT p.is_official
    )
  );

-- Community poll creation: one INSERT policy, preserving the separate official/community rules.
DROP POLICY IF EXISTS "admins can create official polls" ON public.community_polls;
DROP POLICY IF EXISTS "members can create community polls" ON public.community_polls;
CREATE POLICY "members or owner create polls" ON public.community_polls
  FOR INSERT TO authenticated WITH CHECK (
    created_by = (SELECT auth.uid()) AND (
      (is_official = true AND private.is_arena_admin())
      OR (is_official = false AND private.can_post())
    )
  );

-- Match reports: one SELECT predicate preserving participant, submitter, and owner access.
DROP POLICY IF EXISTS "participants can read match reports" ON public.match_reports;
DROP POLICY IF EXISTS "players can read own reports" ON public.match_reports;
DROP POLICY IF EXISTS "staff can read match reports" ON public.match_reports;
CREATE POLICY "participants submitters or owner read reports" ON public.match_reports
  FOR SELECT TO authenticated USING (
    submitted_by = (SELECT auth.uid())
    OR private.is_arena_staff()
    OR EXISTS (
      SELECT 1 FROM public.matches m
      WHERE m.id = match_reports.match_id
        AND ((m.player_1 = (SELECT auth.uid())) OR (m.player_2 = (SELECT auth.uid())))
    )
  );

-- Official announcements: one read rule, owner-only writes.
DROP POLICY IF EXISTS "admins manage announcements" ON public.official_announcements;
DROP POLICY IF EXISTS "public can read published announcements" ON public.official_announcements;
CREATE POLICY "read published announcements or owner" ON public.official_announcements
  FOR SELECT TO anon, authenticated
  USING (published_at IS NOT NULL OR private.is_arena_admin());
CREATE POLICY "owner inserts announcements" ON public.official_announcements
  FOR INSERT TO authenticated WITH CHECK (private.is_arena_admin());
CREATE POLICY "owner updates announcements" ON public.official_announcements
  FOR UPDATE TO authenticated USING (private.is_arena_admin()) WITH CHECK (private.is_arena_admin());
CREATE POLICY "owner deletes announcements" ON public.official_announcements
  FOR DELETE TO authenticated USING (private.is_arena_admin());

-- Player cards: preserve published visibility, contributor visibility, and owner review.
DROP POLICY IF EXISTS "Arena owner can import card entries" ON public.player_cards;
DROP POLICY IF EXISTS "Signed-in Arena players can submit card entries" ON public.player_cards;
CREATE POLICY "Arena players or owner submit unpublished cards" ON public.player_cards
  FOR INSERT TO authenticated WITH CHECK (
    created_by = (SELECT auth.uid()) AND published = false AND (
      EXISTS (
        SELECT 1 FROM public.tournament_admins a
        WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'
      )
      OR EXISTS (
        SELECT 1 FROM public.players p
        WHERE p.id = (SELECT auth.uid())
          AND p.status = ANY (ARRAY['registered','active','waitlisted']::text[])
      )
    )
  );
DROP POLICY IF EXISTS "Arena owner can review card submissions" ON public.player_cards;
DROP POLICY IF EXISTS "Contributors can view their own card submissions" ON public.player_cards;
DROP POLICY IF EXISTS "Published player cards are public" ON public.player_cards;
CREATE POLICY "published own or owner review cards" ON public.player_cards
  FOR SELECT TO anon, authenticated USING (
    published = true
    OR created_by = (SELECT auth.uid())
    OR EXISTS (
      SELECT 1 FROM public.tournament_admins a
      WHERE a.user_id = (SELECT auth.uid()) AND a.role = 'owner'
    )
  );

-- Player profile: one SELECT policy for own profile and public profile fields.
DROP POLICY IF EXISTS "players can read own profile" ON public.players;
DROP POLICY IF EXISTS "public can read public player fields" ON public.players;
CREATE POLICY "read own or public player profile" ON public.players
  FOR SELECT TO anon, authenticated USING (
    id = (SELECT auth.uid())
    OR status = ANY (ARRAY['registered','active','waitlisted']::text[])
  );
