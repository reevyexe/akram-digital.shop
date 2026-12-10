CREATE OR REPLACE FUNCTION public.set_tournament_champion_on_completion()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO 'public'
AS $function$
BEGIN
  IF NEW.status = 'completed' AND OLD.status IS DISTINCT FROM 'completed' THEN
    -- The champion is the recorded winner of the final, not the player with
    -- the best aggregate record across group and knockout matches.
    SELECT m.winner_player_id, m.winner_player_id_archived
      INTO NEW.champion_player_id, NEW.champion_player_id_archived
    FROM public.matches AS m
    WHERE m.tournament_id = NEW.id
      AND m.stage = 'final'
      AND m.status = 'confirmed'
      AND COALESCE(m.winner_player_id, m.winner_player_id_archived) IS NOT NULL
    ORDER BY m.confirmed_at DESC NULLS LAST, m.created_at DESC
    LIMIT 1;

    NEW.completed_at := COALESCE(NEW.completed_at, now());
  END IF;

  RETURN NEW;
END;
$function$;
