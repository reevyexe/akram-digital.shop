-- Let each player see their own Instagram link while preserving active-member-only visibility to other viewers.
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
    AND EXISTS (
      SELECT 1
      FROM public.players AS viewer
      WHERE viewer.id = (SELECT auth.uid())
        AND viewer.is_banned IS FALSE
        AND (
          viewer.id = target.id
          OR viewer.status = 'active'
        )
    );
$function$;
