-- Keep restricted/disqualified Arena players from writing through direct PostgREST or Storage calls.
-- Reuse the single server-defined membership predicate for consistent access decisions.

ALTER POLICY "members can create community replies" ON public.community_replies
  WITH CHECK (author_id = (SELECT auth.uid()) AND private.can_post());

ALTER POLICY "authors and admins can edit community posts" ON public.community_posts
  USING ((author_id = (SELECT auth.uid()) AND private.can_post()) OR private.is_arena_admin())
  WITH CHECK ((author_id = (SELECT auth.uid()) AND private.can_post()) OR private.is_arena_admin());

ALTER POLICY "authors and admins can edit community replies" ON public.community_replies
  USING ((author_id = (SELECT auth.uid()) AND private.can_post()) OR private.is_arena_admin())
  WITH CHECK ((author_id = (SELECT auth.uid()) AND private.can_post()) OR private.is_arena_admin());

ALTER POLICY "poll owners and admins can update polls" ON public.community_polls
  USING ((created_by = (SELECT auth.uid()) AND private.can_post()) OR private.is_arena_admin())
  WITH CHECK ((created_by = (SELECT auth.uid()) AND private.can_post()) OR private.is_arena_admin());

ALTER POLICY "poll owners or Arena owner insert options" ON public.community_poll_options
  WITH CHECK (
    private.is_arena_admin()
    OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid())
        AND NOT p.is_official
        AND private.can_post()
    )
  );

ALTER POLICY "poll owners or Arena owner update options" ON public.community_poll_options
  USING (
    private.is_arena_admin()
    OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid())
        AND NOT p.is_official
        AND private.can_post()
    )
  )
  WITH CHECK (
    private.is_arena_admin()
    OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid())
        AND NOT p.is_official
        AND private.can_post()
    )
  );

ALTER POLICY "poll owners or Arena owner delete options" ON public.community_poll_options
  USING (
    private.is_arena_admin()
    OR EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND p.created_by = (SELECT auth.uid())
        AND NOT p.is_official
        AND private.can_post()
    )
  );

ALTER POLICY "public can read poll options" ON public.community_poll_options
  USING (
    EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_options.poll_id
        AND (NOT p.is_official OR p.published_at IS NOT NULL OR private.is_arena_admin())
    )
  );

ALTER POLICY "members can vote once per poll" ON public.community_poll_votes
  WITH CHECK (
    voter_id = (SELECT auth.uid())
    AND private.can_post()
    AND EXISTS (
      SELECT 1 FROM public.community_polls p
      WHERE p.id = community_poll_votes.poll_id
        AND NOT p.is_closed
        AND (p.closes_at IS NULL OR p.closes_at > now())
        AND (NOT p.is_official OR p.published_at IS NOT NULL)
    )
    AND EXISTS (
      SELECT 1 FROM public.community_poll_options o
      WHERE o.id = community_poll_votes.option_id
        AND o.poll_id = community_poll_votes.poll_id
    )
  );

ALTER POLICY "participants can check in" ON public.match_attendance
  WITH CHECK (
    player_id = (SELECT auth.uid())
    AND private.can_post()
    AND EXISTS (
      SELECT 1 FROM public.matches m
      WHERE m.id = match_attendance.match_id
        AND m.status = 'scheduled'
        AND m.preparation_started_at IS NOT NULL
        AND (m.player_1 = (SELECT auth.uid()) OR m.player_2 = (SELECT auth.uid()))
    )
  );

ALTER POLICY "participants can submit match reports" ON public.match_reports
  WITH CHECK (
    submitted_by = (SELECT auth.uid())
    AND private.can_post()
    AND status = 'pending'
    AND screenshot_path IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.matches m
      WHERE m.id = match_reports.match_id
        AND m.status = 'scheduled'
        AND m.preparation_started_at IS NOT NULL
        AND (m.player_1 = (SELECT auth.uid()) OR m.player_2 = (SELECT auth.uid()))
        AND (
          (match_reports.proposed_score_1 <> match_reports.proposed_score_2
            AND match_reports.proposed_winner_player_id IS NULL)
          OR
          (match_reports.proposed_score_1 = match_reports.proposed_score_2
            AND (
              (m.stage = 'group' AND match_reports.proposed_winner_player_id IS NULL)
              OR
              (m.stage <> 'group'
                AND match_reports.proposed_winner_player_id IN (m.player_1, m.player_2))
            ))
        )
    )
  );

ALTER POLICY "Arena members can send friend requests" ON public.friendships
  WITH CHECK (
    requested_by = (SELECT auth.uid())
    AND private.can_post()
    AND ((SELECT auth.uid()) = user_low OR (SELECT auth.uid()) = user_high)
    AND EXISTS (
      SELECT 1 FROM public.players p
      WHERE p.id = friendships.user_low
        AND p.status IN ('registered','active','waitlisted')
    )
    AND EXISTS (
      SELECT 1 FROM public.players p
      WHERE p.id = friendships.user_high
        AND p.status IN ('registered','active','waitlisted')
    )
  );

ALTER POLICY "Friends can create rivalries" ON public.rivalries
  WITH CHECK (
    created_by = (SELECT auth.uid())
    AND private.can_post()
    AND ((SELECT auth.uid()) = user_low OR (SELECT auth.uid()) = user_high)
    AND EXISTS (
      SELECT 1 FROM public.friendships f
      WHERE f.user_low = rivalries.user_low
        AND f.user_high = rivalries.user_high
        AND f.status = 'accepted'
    )
  );

ALTER POLICY "published own or owner review cards" ON public.player_cards
  USING (
    created_by = (SELECT auth.uid())
    OR private.is_arena_admin()
  );

ALTER POLICY "Arena players or owner submit unpublished cards" ON public.player_cards
  WITH CHECK (
    created_by = (SELECT auth.uid())
    AND published = false
    AND (private.is_arena_admin() OR private.can_post())
  );

ALTER POLICY "fixture participants upload evidence" ON storage.objects
  WITH CHECK (
    bucket_id = 'arena-match-evidence'
    AND private.can_post()
    AND split_part(name, '/', 2) = (SELECT auth.uid())::text
    AND EXISTS (
      SELECT 1 FROM public.matches m
      WHERE m.id::text = split_part(objects.name, '/', 1)
        AND m.status = 'scheduled'
        AND m.preparation_started_at IS NOT NULL
        AND (m.player_1 = (SELECT auth.uid()) OR m.player_2 = (SELECT auth.uid()))
    )
  );
