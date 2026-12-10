-- Publicly expose only owner-role rows so the Arena can render the site-owner badge.
grant select on public.tournament_admins to anon, authenticated;
drop policy if exists "Public can view site owner badge" on public.tournament_admins;
create policy "Public can view site owner badge"
  on public.tournament_admins
  for select
  to anon, authenticated
  using (role = 'owner');
