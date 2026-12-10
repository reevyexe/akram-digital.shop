DROP POLICY IF EXISTS "participants can check in" ON public.match_attendance;
CREATE POLICY "participants can check in during match window"
ON public.match_attendance FOR INSERT TO authenticated
WITH CHECK (
  player_id = (SELECT auth.uid()) AND private.can_post()
  AND EXISTS (
    SELECT 1 FROM public.matches m
    WHERE m.id = match_attendance.match_id AND m.status = 'scheduled'
      AND m.preparation_started_at IS NOT NULL AND m.result_deadline_at IS NOT NULL
      AND now() >= m.preparation_started_at + interval '12 hours'
      AND now() < m.result_deadline_at
      AND (m.player_1 = (SELECT auth.uid()) OR m.player_2 = (SELECT auth.uid()))
  )
);