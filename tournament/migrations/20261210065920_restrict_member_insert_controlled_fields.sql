-- Attempt to keep server-owned metadata out of member-created records.
-- Follow-up migration 20261210070045 also removes broad table-level INSERT grants.
REVOKE INSERT (is_pinned, pinned_at, pinned_by) ON public.community_posts FROM authenticated;
REVOKE INSERT (status) ON public.friendships FROM authenticated;
REVOKE INSERT (checked_in_at) ON public.match_attendance FROM authenticated;
REVOKE INSERT (id, created_at, submitted_at, status, reviewed_by, reviewed_at, ai_review_status, ai_review_notes) ON public.match_reports FROM authenticated;
