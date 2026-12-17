-- Run after arena-community-moderation.sql against the Arena test database.
BEGIN;
CREATE EXTENSION IF NOT EXISTS pgtap WITH SCHEMA extensions;
SELECT plan(9);

SELECT ok(EXISTS (
  SELECT 1 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='community_posts' AND column_name='moderation_status'
), 'community posts carry moderation state');
SELECT ok(EXISTS (
  SELECT 1 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='community_replies' AND column_name='moderation_status'
), 'community replies carry moderation state');
SELECT ok(EXISTS (
  SELECT 1 FROM information_schema.columns
  WHERE table_schema='public' AND table_name='community_polls' AND column_name='moderation_status'
), 'community polls carry moderation state');

SELECT ok(EXISTS (
  SELECT 1 FROM pg_trigger
  WHERE tgname='community_posts_moderation_guard' AND NOT tgisinternal
), 'post inserts and edits are guarded');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_trigger
  WHERE tgname='community_replies_moderation_guard' AND NOT tgisinternal
), 'reply inserts and edits are guarded');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_trigger
  WHERE tgname='community_polls_moderation_guard' AND NOT tgisinternal
), 'poll inserts and edits are guarded');

SELECT ok(EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='community_posts'
    AND policyname='public can read community posts'
    AND position('moderation_status' in lower(qual))>0
    AND position('approved' in lower(qual))>0
), 'public post reads require approved moderation state or ownership');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='community_replies'
    AND policyname='public can read community replies'
    AND position('moderation_status' in lower(qual))>0
    AND position('approved' in lower(qual))>0
), 'public reply reads require approved moderation state or ownership');
SELECT ok(EXISTS (
  SELECT 1 FROM pg_policies
  WHERE schemaname='public' AND tablename='community_polls'
    AND policyname='public can read community polls'
    AND position('moderation_status' in lower(qual))>0
    AND position('approved' in lower(qual))>0
), 'public non-official poll reads require approved moderation state or ownership');

SELECT * FROM finish();
ROLLBACK;
