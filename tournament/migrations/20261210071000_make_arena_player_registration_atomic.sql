create or replace function public.register_arena_player_atomic(
  p_user_id uuid,
  p_tournament_id uuid,
  p_email text,
  p_display_name text,
  p_club_id uuid,
  p_instagram_url text,
  p_rules_version text
)
returns jsonb
language plpgsql
security invoker
set search_path = pg_catalog, public
as $$
declare
  v_player public.players%rowtype;
begin
  insert into public.players (
    id, tournament_id, email, email_verified, display_name, club_id,
    instagram_url, rules_accepted_at, rules_version, status
  )
  values (
    p_user_id, p_tournament_id, p_email, true, p_display_name, p_club_id,
    p_instagram_url, now(), p_rules_version, 'registered'
  )
  returning * into v_player;

  insert into public.player_profiles (user_id, preferred_club_id)
  values (p_user_id, p_club_id)
  on conflict (user_id) do update
    set preferred_club_id = excluded.preferred_club_id;

  return jsonb_build_object(
    'id', v_player.id,
    'display_name', v_player.display_name,
    'status', v_player.status,
    'tournament_id', v_player.tournament_id,
    'club_id', v_player.club_id,
    'instagram_url', v_player.instagram_url,
    'availability_status', v_player.availability_status
  );
end;
$$;

revoke all on function public.register_arena_player_atomic(uuid, uuid, text, text, uuid, text, text) from public, anon, authenticated;
grant execute on function public.register_arena_player_atomic(uuid, uuid, text, text, uuid, text, text) to service_role;
