-- Replace broad table-level member INSERT grants with the exact fields used by the public UI.
REVOKE INSERT ON TABLE public.community_posts,public.community_replies,public.community_polls,public.community_poll_options,public.community_poll_votes,public.friendships,public.match_attendance,public.match_reports FROM authenticated;
GRANT INSERT (author_id,body) ON public.community_posts TO authenticated;
GRANT INSERT (author_id,post_id,body) ON public.community_replies TO authenticated;
GRANT INSERT (created_by,question) ON public.community_polls TO authenticated;
GRANT INSERT (poll_id,option_text,sort_order) ON public.community_poll_options TO authenticated;
GRANT INSERT (poll_id,option_id,voter_id) ON public.community_poll_votes TO authenticated;
GRANT INSERT (user_low,user_high,requested_by) ON public.friendships TO authenticated;
GRANT INSERT (match_id,player_id) ON public.match_attendance TO authenticated;
GRANT INSERT (match_id,submitted_by,proposed_score_1,proposed_score_2,proposed_winner_player_id,notes,screenshot_path) ON public.match_reports TO authenticated;
REVOKE UPDATE ON TABLE public.community_polls FROM authenticated;
GRANT UPDATE (question,closes_at,is_closed) ON public.community_polls TO authenticated;
