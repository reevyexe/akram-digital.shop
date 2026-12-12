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

-- A single restrictive policy on every RLS-enabled public table closes the
-- direct-auth.uid() gap without rewriting each table's existing ownership rules.
-- Anonymous/public reads remain unchanged; service_role is not targeted.
create or replace function private.has_active_session()
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from auth.sessions s
    where s.id = case
      when ((select auth.jwt())->>'session_id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        then ((select auth.jwt())->>'session_id')::uuid
      else null::uuid
    end
      and s.user_id = (select auth.uid())
      and (s.not_after is null or s.not_after > statement_timestamp())
  );
$function$;

revoke all on function private.has_active_session() from public, anon;
grant execute on function private.has_active_session() to authenticated, service_role;

-- Never trust a same-named policy merely because it exists. A stale or
-- permissive policy named require_active_auth_session would otherwise bypass
-- the session boundary while causing the migration to silently skip creation.
create or replace function private.ensure_active_session_policy(p_table_oid oid)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_schema name;
  v_table name;
  v_rls_enabled boolean;
  v_authenticated_oid oid;
  v_policy record;
begin
  select n.nspname, c.relname, c.relrowsecurity
    into v_schema, v_table, v_rls_enabled
  from pg_catalog.pg_class c
  join pg_catalog.pg_namespace n on n.oid = c.relnamespace
  where c.oid = p_table_oid
    and c.relkind in ('r','p');

  if not found or v_schema <> 'public' then
    raise exception 'Active-session policy target must be an existing public table.';
  end if;
  if not v_rls_enabled then
    raise exception 'RLS must be enabled before installing the active-session policy on %.%.', v_schema, v_table;
  end if;

  select r.oid into v_authenticated_oid
  from pg_catalog.pg_roles r
  where r.rolname = 'authenticated';
  if v_authenticated_oid is null then
    raise exception 'The authenticated database role is required for the active-session policy.';
  end if;

  select
    p.polpermissive,
    p.polcmd,
    p.polroles,
    pg_catalog.pg_get_expr(p.polqual, p.polrelid) as using_expr,
    pg_catalog.pg_get_expr(p.polwithcheck, p.polrelid) as check_expr
  into v_policy
  from pg_catalog.pg_policy p
  where p.polrelid = p_table_oid
    and p.polname = 'require_active_auth_session';

  if found then
    if v_policy.polpermissive
       or v_policy.polcmd <> '*'
       or v_policy.polroles <> array[v_authenticated_oid]::oid[]
       or pg_catalog.strpos(pg_catalog.lower(coalesce(v_policy.using_expr, '')), 'private.has_active_session') = 0
       or pg_catalog.strpos(pg_catalog.lower(coalesce(v_policy.check_expr, '')), 'private.has_active_session') = 0 then
      raise exception 'Unexpected pre-existing require_active_auth_session policy on %.%; refusing to trust it.', v_schema, v_table;
    end if;
  else
    execute pg_catalog.format(
      'create policy require_active_auth_session on %I.%I as restrictive for all to authenticated using ((select private.has_active_session())) with check ((select private.has_active_session()))',
      v_schema, v_table
    );
  end if;
end;
$function$;

revoke all on function private.ensure_active_session_policy(oid) from public, anon, authenticated;

do $policy$
declare
  t record;
begin
  for t in
    select c.oid
    from pg_catalog.pg_class c
    join pg_catalog.pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r','p')
      and c.relrowsecurity
  loop
    perform private.ensure_active_session_policy(t.oid);
  end loop;
end;
$policy$;

-- These SECURITY DEFINER helpers bypass table RLS internally, so they must
-- explicitly honor the same session check themselves.
create or replace function private.can_post()
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select private.has_active_session() and exists (
    select 1 from public.players p
    where p.id = (select auth.uid())
      and p.status in ('registered', 'active', 'waitlisted')
      and not p.is_banned
  );
$function$;

create or replace function private.is_arena_admin()
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select private.has_active_session() and exists (
    select 1 from public.tournament_admins a
    where a.user_id = (select auth.uid()) and a.role = 'owner'
  );
$function$;

create or replace function private.is_arena_staff()
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select private.has_active_session() and exists (
    select 1 from public.tournament_admins a
    where a.user_id = (select auth.uid()) and a.role = 'owner'
  );
$function$;

create or replace function private.visible_instagram_url(p_user_id uuid)
returns text
language sql
stable
security definer
set search_path to ''
as $function$
  select target.instagram_url
  from public.players as target
  where target.id = p_user_id
    and private.has_active_session()
    and exists (
      select 1
      from public.players as viewer
      where viewer.id = (select auth.uid())
        and viewer.is_banned is false
        and (viewer.id = p_user_id or viewer.status = 'active')
    );
$function$;

create or replace function public.is_active_auth_session(
  p_session_id uuid,
  p_user_id uuid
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
      and (s.not_after is null or s.not_after > statement_timestamp())
  );
$function$;

revoke all on function public.is_active_auth_session(uuid, uuid) from public, anon, authenticated;
grant execute on function public.is_active_auth_session(uuid, uuid) to service_role;

-- Keep the same session boundary on future public tables created by migrations.
create or replace function public.rls_auto_enable()
returns event_trigger
language plpgsql
security definer
set search_path to 'pg_catalog'
as $function$
declare
  cmd record;
  tbl name;
begin
  for cmd in
    select *
    from pg_catalog.pg_event_trigger_ddl_commands()
    where command_tag in ('CREATE TABLE', 'CREATE TABLE AS', 'SELECT INTO')
      and object_type in ('table', 'partitioned table')
  loop
    if cmd.schema_name = 'public' then
      select c.relname into tbl
      from pg_catalog.pg_class c
      where c.oid = cmd.objid;

      if tbl is not null then
        execute format('alter table %I.%I enable row level security', cmd.schema_name, tbl);

        perform private.ensure_active_session_policy(cmd.objid);

        raise log 'rls_auto_enable: enabled RLS and session guard on %', cmd.object_identity;
      end if;
    else
      raise log 'rls_auto_enable: skip % (schema not enforced: %)', cmd.object_identity, cmd.schema_name;
    end if;
  end loop;
end;
$function$;

-- Match evidence uses its own RLS policies; add the same session boundary there.
-- Other storage buckets, if added later, retain their existing access rules.
drop policy if exists require_active_auth_session_for_match_evidence on storage.objects;

create policy require_active_auth_session_for_match_evidence
  on storage.objects as restrictive
  for all to authenticated
  using (
    bucket_id <> 'arena-match-evidence'
    or (select private.has_active_session())
  )
  with check (
    bucket_id <> 'arena-match-evidence'
    or (select private.has_active_session())
  );
