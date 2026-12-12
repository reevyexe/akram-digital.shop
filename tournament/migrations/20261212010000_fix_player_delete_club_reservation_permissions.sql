-- Account deletion invokes the players DELETE trigger while Supabase Auth uses
-- the supabase_auth_admin role. The trigger must update the reserved-club
-- indicator with its own narrowly scoped owner privileges; the previous
-- invoker-security function failed with SQLSTATE 42501 (permission denied
-- for table clubs), causing auth.admin.deleteUser() to return unexpected_failure.

CREATE OR REPLACE FUNCTION public.sync_club_reservation()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF TG_OP = 'DELETE' THEN
    IF OLD.club_id IS NOT NULL THEN
      UPDATE public.clubs AS c
      SET is_reserved = EXISTS (
        SELECT 1
        FROM public.players AS p
        WHERE p.club_id = OLD.club_id
          AND p.status IN ('registered', 'active')
      )
      WHERE c.id = OLD.club_id;
    END IF;
    RETURN OLD;
  END IF;

  IF TG_OP = 'UPDATE'
     AND OLD.club_id IS NOT NULL
     AND OLD.club_id IS DISTINCT FROM NEW.club_id THEN
    UPDATE public.clubs AS c
    SET is_reserved = EXISTS (
      SELECT 1
      FROM public.players AS p
      WHERE p.club_id = OLD.club_id
        AND p.status IN ('registered', 'active')
    )
    WHERE c.id = OLD.club_id;
  END IF;

  IF NEW.club_id IS NOT NULL THEN
    UPDATE public.clubs AS c
    SET is_reserved = EXISTS (
      SELECT 1
      FROM public.players AS p
      WHERE p.club_id = NEW.club_id
        AND p.status IN ('registered', 'active')
    )
    WHERE c.id = NEW.club_id;
  END IF;

  RETURN NEW;
END;
$function$;

COMMENT ON FUNCTION public.sync_club_reservation() IS
  'Maintains club reservation state with a fixed search path and definer privileges so Auth-driven player deletion can safely update the club row.';
