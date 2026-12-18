CREATE INDEX IF NOT EXISTS arena_draw_email_outbox_user_id_idx
  ON public.arena_draw_email_outbox (user_id);

CREATE INDEX IF NOT EXISTS arena_group_qualification_overrides_admin_user_id_idx
  ON public.arena_group_qualification_overrides (admin_user_id);

CREATE INDEX IF NOT EXISTS arena_group_qualification_overrides_group_id_idx
  ON public.arena_group_qualification_overrides (group_id);
