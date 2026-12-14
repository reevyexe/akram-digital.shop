grant select (id, tournament_id, display_name, club_id, status) on public.players to anon, authenticated; grant update (status) on public.friendships to authenticated;
