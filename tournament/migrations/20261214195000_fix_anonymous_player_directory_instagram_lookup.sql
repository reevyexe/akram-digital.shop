-- Expose only the existing privacy-checked Instagram lookup to the public
-- directory view. Do not grant USAGE on the private schema to API roles.
CREATE OR REPLACE FUNCTION public.visible_instagram_url(p_user_id uuid)
RETURNS text
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT private.visible_instagram_url(p_user_id);
$function$;

REVOKE ALL ON FUNCTION public.visible_instagram_url(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.visible_instagram_url(uuid) TO anon, authenticated;

CREATE OR REPLACE VIEW public.arena_player_directory AS
  SELECT
    p.id,
    p.tournament_id,
    p.group_id,
    p.display_name,
    p.status,
    p.club_id,
    c.name AS base_team_name,
    public.visible_instagram_url(p.id) AS instagram_url,
    p.availability_status,
    false AS is_archived
  FROM public.players AS p
  LEFT JOIN public.clubs AS c ON c.id = p.club_id
UNION ALL
  SELECT
    a.id,
    a.tournament_id,
    a.group_id,
    a.display_name,
    a.status,
    NULL::uuid AS club_id,
    a.base_team_name,
    NULL::text AS instagram_url,
    'unavailable'::text AS availability_status,
    true AS is_archived
  FROM public.archived_players AS a;

ALTER VIEW public.arena_player_directory SET (security_invoker = true);
