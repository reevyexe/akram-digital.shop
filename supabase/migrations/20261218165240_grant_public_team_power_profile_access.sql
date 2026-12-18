-- Reevyexe Arena: expose only the public team-power value and allow
-- authenticated players to update that value on rows permitted by RLS.
-- The existing players UPDATE policy still restricts writes to auth.uid() = id.
GRANT SELECT (team_power) ON TABLE public.players TO anon, authenticated;
GRANT UPDATE (team_power) ON TABLE public.players TO authenticated;
