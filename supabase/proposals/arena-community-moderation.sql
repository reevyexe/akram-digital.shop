-- Keep community submissions private until the server-side moderation workflow approves them.
-- Apply this migration before deploying the updated arena-ai-review function.
ALTER TABLE public.community_posts
  ADD COLUMN IF NOT EXISTS moderation_status text NOT NULL DEFAULT 'pending';
ALTER TABLE public.community_replies
  ADD COLUMN IF NOT EXISTS moderation_status text NOT NULL DEFAULT 'pending';
ALTER TABLE public.community_polls
  ADD COLUMN IF NOT EXISTS moderation_status text NOT NULL DEFAULT 'pending';

ALTER TABLE public.community_posts DROP CONSTRAINT IF EXISTS community_posts_moderation_status_check;
ALTER TABLE public.community_replies DROP CONSTRAINT IF EXISTS community_replies_moderation_status_check;
ALTER TABLE public.community_polls DROP CONSTRAINT IF EXISTS community_polls_moderation_status_check;
ALTER TABLE public.community_posts ADD CONSTRAINT community_posts_moderation_status_check CHECK (moderation_status IN ('pending','approved','removed'));
ALTER TABLE public.community_replies ADD CONSTRAINT community_replies_moderation_status_check CHECK (moderation_status IN ('pending','approved','removed'));
ALTER TABLE public.community_polls ADD CONSTRAINT community_polls_moderation_status_check CHECK (moderation_status IN ('pending','approved','removed'));

-- Preserve visibility for legacy content unless an unresolved moderation report exists.
UPDATE public.community_posts p SET moderation_status = CASE
  WHEN EXISTS (SELECT 1 FROM public.moderation_reports r WHERE r.content_type='post' AND r.content_id=p.id AND r.ai_status='pending')
  THEN 'pending' ELSE 'approved' END;
UPDATE public.community_replies p SET moderation_status = CASE
  WHEN EXISTS (SELECT 1 FROM public.moderation_reports r WHERE r.content_type='reply' AND r.content_id=p.id AND r.ai_status='pending')
  THEN 'pending' ELSE 'approved' END;
UPDATE public.community_polls p SET moderation_status = CASE
  WHEN EXISTS (SELECT 1 FROM public.moderation_reports r WHERE r.content_type='poll' AND r.content_id=p.id AND r.ai_status='pending')
  THEN 'pending' ELSE 'approved' END;

CREATE INDEX IF NOT EXISTS community_posts_moderation_feed_idx ON public.community_posts (moderation_status, created_at DESC);
CREATE INDEX IF NOT EXISTS community_replies_moderation_feed_idx ON public.community_replies (moderation_status, created_at);
CREATE INDEX IF NOT EXISTS community_polls_moderation_feed_idx ON public.community_polls (moderation_status, created_at DESC);

CREATE OR REPLACE FUNCTION private.guard_community_moderation_state()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = pg_catalog, public, private
AS $$
BEGIN
  -- Only the trusted server role and an Arena owner may set approval state.
  IF current_user = 'service_role' OR private.is_arena_admin() THEN
    RETURN NEW;
  END IF;

  IF TG_OP = 'INSERT' THEN
    NEW.moderation_status := 'pending';
  ELSIF TG_TABLE_NAME = 'community_polls' THEN
    IF NEW.question IS DISTINCT FROM OLD.question THEN
      NEW.moderation_status := 'pending';
    ELSE
      NEW.moderation_status := OLD.moderation_status;
    END IF;
  ELSE
    IF NEW.body IS DISTINCT FROM OLD.body THEN
      NEW.moderation_status := 'pending';
    ELSE
      NEW.moderation_status := OLD.moderation_status;
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION private.guard_community_moderation_state() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS community_posts_moderation_guard ON public.community_posts;
CREATE TRIGGER community_posts_moderation_guard
  BEFORE INSERT OR UPDATE ON public.community_posts
  FOR EACH ROW EXECUTE FUNCTION private.guard_community_moderation_state();
DROP TRIGGER IF EXISTS community_replies_moderation_guard ON public.community_replies;
CREATE TRIGGER community_replies_moderation_guard
  BEFORE INSERT OR UPDATE ON public.community_replies
  FOR EACH ROW EXECUTE FUNCTION private.guard_community_moderation_state();
DROP TRIGGER IF EXISTS community_polls_moderation_guard ON public.community_polls;
CREATE TRIGGER community_polls_moderation_guard
  BEFORE INSERT OR UPDATE ON public.community_polls
  FOR EACH ROW EXECUTE FUNCTION private.guard_community_moderation_state();

DROP POLICY IF EXISTS "public can read community posts" ON public.community_posts;
CREATE POLICY "public can read community posts"
  ON public.community_posts FOR SELECT
  USING (
    moderation_status = 'approved'
    OR author_id = (SELECT auth.uid())
    OR private.is_arena_admin()
  );

DROP POLICY IF EXISTS "public can read community replies" ON public.community_replies;
CREATE POLICY "public can read community replies"
  ON public.community_replies FOR SELECT
  USING (
    moderation_status = 'approved'
    OR author_id = (SELECT auth.uid())
    OR private.is_arena_admin()
  );

DROP POLICY IF EXISTS "public can read community polls" ON public.community_polls;
CREATE POLICY "public can read community polls"
  ON public.community_polls FOR SELECT
  USING (
    (is_official = true AND (published_at IS NOT NULL OR private.is_arena_admin()))
    OR (
      is_official = false
      AND (
        moderation_status = 'approved'
        OR created_by = (SELECT auth.uid())
        OR private.is_arena_admin()
      )
    )
  );
