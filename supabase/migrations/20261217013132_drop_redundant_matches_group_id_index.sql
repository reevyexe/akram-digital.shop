-- The composite index on (group_id, tournament_id) already covers
-- group_id lookups and the matches_group_id foreign-key checks.
-- Remove the narrower duplicate to reduce write and storage overhead.
DROP INDEX IF EXISTS public.idx_matches_group_id;
