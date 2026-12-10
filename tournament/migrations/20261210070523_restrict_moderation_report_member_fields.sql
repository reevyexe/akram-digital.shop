REVOKE INSERT ON public.moderation_reports FROM authenticated;
GRANT INSERT (content_type, content_id, reported_by, reason) ON public.moderation_reports TO authenticated;
