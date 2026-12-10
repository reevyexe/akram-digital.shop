-- Enforce account-deletion freshness against the caller's own Auth session.
-- Unlike auth.users.last_sign_in_at, auth.sessions.created_at is session-specific
-- and is not refreshed when a different device signs in.
create or replace function public.is_recent_auth_session(
  p_session_id uuid,
  p_user_id uuid,
  p_max_age_seconds integer
)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from auth.sessions s
    where s.id = p_session_id
      and s.user_id = p_user_id
      and s.created_at is not null
      and s.created_at >= statement_timestamp()
        - make_interval(secs => greatest(1, least(coalesce(p_max_age_seconds, 600), 3600)))
      and (s.not_after is null or s.not_after > statement_timestamp())
  );
$function$;

revoke all on function public.is_recent_auth_session(uuid, uuid, integer) from public, anon, authenticated;
grant execute on function public.is_recent_auth_session(uuid, uuid, integer) to service_role;
