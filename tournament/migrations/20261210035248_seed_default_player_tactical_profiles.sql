insert into public.player_tactical_profiles (user_id)
select id from public.players
on conflict (user_id) do nothing;

create or replace function public.create_default_player_tactical_profile()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.player_tactical_profiles (user_id)
  values (new.id)
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists players_create_default_tactical_profile on public.players;
create trigger players_create_default_tactical_profile
after insert on public.players
for each row execute function public.create_default_player_tactical_profile();

