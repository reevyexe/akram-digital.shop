-- The site owner must be able to review player Instagram links even when
-- the owner account is not itself an active tournament participant.
-- Active, non-banned members retain directory-wide visibility; other members
-- can still see only their own link.
CREATE OR REPLACE FUNCTION private.visible_instagram_url(p_user_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT target.instagram_url
  FROM public.players AS target
  WHERE target.id = p_user_id
    AND private.has_active_session()
    AND (
      private.is_arena_admin()
      OR EXISTS (
        SELECT 1
        FROM public.players AS viewer
        WHERE viewer.id = (SELECT auth.uid())
          AND viewer.is_banned IS FALSE
          AND (
            viewer.id = target.id
            OR viewer.status = 'active'
          )
      )
    );
$function$;
