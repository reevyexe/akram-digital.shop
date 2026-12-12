-- Automatically schedule a full 16-player Arena tournament to start ten days
-- after registration closes; this rule overrides any earlier owner-selected start time.
CREATE OR REPLACE FUNCTION private.close_registration_when_full()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  capacity integer;
  current_status text;
  registered_count integer;
  player_ids uuid[];
  new_group_id uuid;
  group_index integer;
  player_index integer;
  group_names text[] := array['Group A','Group B','Group C','Group D'];
BEGIN
  IF NEW.status NOT IN ('registered','active') THEN
    RETURN NEW;
  END IF;

  SELECT t.max_players,t.status INTO capacity,current_status
  FROM public.tournaments t
  WHERE t.id = NEW.tournament_id
  FOR UPDATE;

  IF capacity IS NULL OR current_status <> 'registration_open' THEN
    RETURN NEW;
  END IF;

  SELECT count(*) INTO registered_count
  FROM public.players p
  WHERE p.tournament_id = NEW.tournament_id
    AND p.status IN ('registered','active');

  IF registered_count < capacity THEN
    RETURN NEW;
  END IF;

  UPDATE public.tournaments
  SET status = 'registration_closed',
      registration_closed_at = coalesce(registration_closed_at,now()),
      scheduled_start_at = coalesce(registration_closed_at,now()) + interval '10 days'
  WHERE id = NEW.tournament_id AND status = 'registration_open';

  -- The first Arena tournament is a 16-player competition: draw once, then lock groups.
  IF capacity = 16
     AND NOT EXISTS (SELECT 1 FROM public.groups g WHERE g.tournament_id = NEW.tournament_id) THEN
    SELECT array_agg(p.id ORDER BY random()) INTO player_ids
    FROM public.players p
    WHERE p.tournament_id = NEW.tournament_id
      AND p.status IN ('registered','active');

    IF coalesce(cardinality(player_ids),0) = 16 THEN
      FOR group_index IN 1..4 LOOP
        INSERT INTO public.groups(tournament_id,name)
        VALUES (NEW.tournament_id,group_names[group_index])
        RETURNING id INTO new_group_id;

        FOR player_index IN ((group_index - 1) * 4 + 1)..(group_index * 4) LOOP
          UPDATE public.players
          SET group_id = new_group_id
          WHERE id = player_ids[player_index];
        END LOOP;
      END LOOP;

      INSERT INTO public.matches(tournament_id,group_id,player_1,player_2,stage,match_number,status,
                                 player_1_base_team_snapshot,player_2_base_team_snapshot)
      SELECT NEW.tournament_id,pairs.group_id,pairs.player_1,pairs.player_2,'group',pairs.match_number,'scheduled',
             c1.name,c2.name
      FROM (
        SELECT g.id AS group_id,p1.id AS player_1,p2.id AS player_2,
               row_number() OVER (PARTITION BY g.id ORDER BY random())::integer AS match_number
        FROM public.groups g
        JOIN public.players p1 ON p1.group_id = g.id
        JOIN public.players p2 ON p2.group_id = g.id AND p1.id < p2.id
        WHERE g.tournament_id = NEW.tournament_id
      ) pairs
      JOIN public.players p1 ON p1.id=pairs.player_1
      JOIN public.players p2 ON p2.id=pairs.player_2
      LEFT JOIN public.clubs c1 ON c1.id=p1.club_id
      LEFT JOIN public.clubs c2 ON c2.id=p2.club_id;

      UPDATE public.tournaments
      SET draw_at = coalesce(draw_at,now())
      WHERE id = NEW.tournament_id;
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.close_registration_when_full() FROM PUBLIC;

-- Repair any already-closed tournament that lacks an automatic start time.
UPDATE public.tournaments AS t
SET registration_closed_at = coalesce(t.registration_closed_at,now()),
    scheduled_start_at = coalesce(t.registration_closed_at,now()) + interval '10 days'
WHERE t.status = 'registration_closed'
  AND t.scheduled_start_at IS DISTINCT FROM coalesce(t.registration_closed_at,now()) + interval '10 days'
  AND t.max_players > 0
  AND (
    SELECT count(*)
    FROM public.players p
    WHERE p.tournament_id = t.id
      AND p.status IN ('registered','active')
  ) >= t.max_players;
