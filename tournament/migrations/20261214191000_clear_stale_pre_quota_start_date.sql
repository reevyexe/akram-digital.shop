-- Clear an expired scheduled date from an open tournament that has not reached quota.
-- The tournament start is assigned by set_tournament_start_after_quota() when
-- registration closes because the configured player quota has been reached.
UPDATE public.tournaments AS t
SET scheduled_start_at = NULL,
    starts_on = NULL
WHERE t.status = 'registration_open'
  AND t.max_players IS NOT NULL
  AND t.max_players > 0
  AND t.scheduled_start_at IS NOT NULL
  AND t.scheduled_start_at <= now()
  AND (
    SELECT count(*)::integer
    FROM public.players AS p
    WHERE p.tournament_id = t.id
      AND p.status IN ('registered', 'active')
  ) < t.max_players;
