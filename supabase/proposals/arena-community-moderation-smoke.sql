-- Run after arena-community-moderation.sql against the Arena test database.
DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='community_posts' AND column_name='moderation_status') THEN
    RAISE EXCEPTION 'community_posts moderation_status column missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='community_replies' AND column_name='moderation_status') THEN
    RAISE EXCEPTION 'community_replies moderation_status column missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='community_polls' AND column_name='moderation_status') THEN
    RAISE EXCEPTION 'community_polls moderation_status column missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='community_posts_moderation_guard' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'community post moderation trigger missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='community_replies_moderation_guard' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'community reply moderation trigger missing';
  END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_trigger WHERE tgname='community_polls_moderation_guard' AND NOT tgisinternal) THEN
    RAISE EXCEPTION 'community poll moderation trigger missing';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='community_posts'
      AND policyname='public can read community posts'
      AND position('moderation_status' in lower(qual))>0 AND position('approved' in lower(qual))>0
  ) THEN RAISE EXCEPTION 'community post public-read policy is not moderation-gated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='community_replies'
      AND policyname='public can read community replies'
      AND position('moderation_status' in lower(qual))>0 AND position('approved' in lower(qual))>0
  ) THEN RAISE EXCEPTION 'community reply public-read policy is not moderation-gated'; END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies WHERE schemaname='public' AND tablename='community_polls'
      AND policyname='public can read community polls'
      AND position('moderation_status' in lower(qual))>0 AND position('approved' in lower(qual))>0
  ) THEN RAISE EXCEPTION 'community poll public-read policy is not moderation-gated'; END IF;
END;
$$;
