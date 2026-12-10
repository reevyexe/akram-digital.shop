-- Batch 5: remove privileges that have no legitimate use on read-only API views,
-- and prevent direct RPC invocation of a trigger-only function.
REVOKE REFERENCES, TRIGGER, TRUNCATE
ON TABLE
  public.arena_group_standings,
  public.arena_leaderboards,
  public.arena_player_directory,
  public.community_poll_results,
  public.player_tournament_stats,
  public.tournament_leaderboard
FROM anon, authenticated;

-- The function remains attached to the tournament UPDATE trigger. PostgreSQL
-- executes trigger functions as part of the triggering statement; clients do
-- not need EXECUTE permission to cause the trigger to run.
REVOKE EXECUTE
ON FUNCTION public.set_tournament_champion_on_completion()
FROM PUBLIC, anon, authenticated;
