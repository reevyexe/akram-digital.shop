-- Remove client privileges that are not needed by the Arena UI.
-- Keep row-level policies and the existing column-scoped CRUD grants unchanged.
REVOKE MAINTAIN, REFERENCES, TRIGGER, TRUNCATE ON TABLE
  public.admin_inbox,
  public.archived_players,
  public.arena_newsletters,
  public.arena_notifications,
  public.community_poll_options,
  public.community_poll_votes,
  public.community_polls,
  public.community_posts,
  public.community_replies,
  public.match_attendance,
  public.match_result_audit,
  public.moderation_reports,
  public.official_announcements,
  public.player_profiles,
  public.player_tactical_profiles
FROM anon, authenticated;

-- Prevent the same excessive privileges from being reintroduced on future tables.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public
  REVOKE MAINTAIN, REFERENCES, TRIGGER, TRUNCATE ON TABLES FROM anon, authenticated;
ALTER DEFAULT PRIVILEGES FOR ROLE supabase_admin IN SCHEMA public
  REVOKE MAINTAIN, REFERENCES, TRIGGER, TRUNCATE ON TABLES FROM anon, authenticated;
