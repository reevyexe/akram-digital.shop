CREATE OR REPLACE FUNCTION public.admin_moderation_decision(
 p_admin_id uuid,
 p_report_id uuid,
 p_decision text,
 p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $$
DECLARE
 r public.moderation_reports%ROWTYPE;
 target_id uuid;
 v_warning_count smallint;
 reason_text text:=left(coalesce(p_reason,'Administrator moderation decision'),500);
 now_at timestamptz:=clock_timestamp();
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.tournament_admins
  WHERE user_id=p_admin_id AND role='owner'
 ) THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;

 IF p_decision NOT IN ('dismiss','warn','ban','delete_content') THEN
  RETURN jsonb_build_object('success',false,'status',400,'message','Choose dismiss, warn, ban or delete_content.');
 END IF;

 SELECT * INTO r FROM public.moderation_reports
 WHERE id=p_report_id
 FOR UPDATE;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('success',false,'status',404,'message','Moderation report not found.');
 END IF;

 -- Make retries safe without repeating warnings, notifications, or content deletion.
 IF r.ai_status IN ('dismissed','actioned') THEN
  IF (r.ai_status='dismissed' AND p_decision='dismiss')
     OR (r.ai_status='actioned' AND r.admin_decision=p_decision) THEN
   RETURN jsonb_build_object('success',true,'already_applied',true,'target_id',target_id);
  END IF;
  RETURN jsonb_build_object('success',false,'status',409,'message','This moderation report has already been resolved.');
 END IF;

 IF p_decision='dismiss' THEN
  UPDATE public.moderation_reports
  SET ai_status='dismissed',admin_decision='dismissed',reviewed_by=p_admin_id,reviewed_at=now_at
  WHERE id=r.id;
 ELSIF p_decision='delete_content' THEN
  IF r.content_type='post' THEN
   DELETE FROM public.community_posts WHERE id=r.content_id RETURNING author_id INTO target_id;
  ELSIF r.content_type='reply' THEN
   DELETE FROM public.community_replies WHERE id=r.content_id RETURNING author_id INTO target_id;
  ELSIF r.content_type='poll' THEN
   DELETE FROM public.community_polls WHERE id=r.content_id RETURNING created_by INTO target_id;
  END IF;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('success',false,'status',404,'message','The reported content no longer exists.');
  END IF;
  UPDATE public.moderation_reports
  SET ai_status='actioned',admin_decision='delete_content',reviewed_by=p_admin_id,reviewed_at=now_at
  WHERE id=r.id;
 ELSE
  IF r.content_type='post' THEN
   SELECT author_id INTO target_id FROM public.community_posts WHERE id=r.content_id FOR UPDATE;
  ELSIF r.content_type='reply' THEN
   SELECT author_id INTO target_id FROM public.community_replies WHERE id=r.content_id FOR UPDATE;
  ELSIF r.content_type='poll' THEN
   SELECT created_by INTO target_id FROM public.community_polls WHERE id=r.content_id FOR UPDATE;
  END IF;
  IF target_id IS NULL THEN
   RETURN jsonb_build_object('success',false,'status',404,'message','The reported content or its author could not be found.');
  END IF;

  IF p_decision='warn' THEN
   UPDATE public.players
   SET warning_count=least(warning_count::integer+1,32767)::smallint
   WHERE id=target_id AND status IN ('registered','active','waitlisted') AND NOT is_banned
   RETURNING warning_count INTO v_warning_count;
   IF NOT FOUND THEN
    RETURN jsonb_build_object('success',false,'status',404,'message','The player is no longer eligible for a warning.');
   END IF;
   INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
   VALUES(target_id,'community_warning','Arena community warning',
    'A community moderator has issued a warning about content that did not follow the Arena rules.',
    '/tournament/hub.html',r.content_id);
  ELSE
   UPDATE public.players
   SET is_banned=true,banned_at=now_at,ban_reason=reason_text,status='disqualified'
   WHERE id=target_id AND NOT is_banned;
   IF NOT FOUND THEN
    RETURN jsonb_build_object('success',false,'status',409,'message','The player is already banned or is no longer eligible.');
   END IF;
   INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
   VALUES(target_id,'account_banned','Arena account restricted',
    'Your Arena account has been restricted by an administrator. Contact the organiser if you believe this is a mistake.',
    '/tournament/',r.content_id);
  END IF;

  UPDATE public.moderation_reports
  SET ai_status='actioned',admin_decision=p_decision,reviewed_by=p_admin_id,reviewed_at=now_at
  WHERE id=r.id;
 END IF;

 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'moderation_'||p_decision,'moderation_report',r.id,
  jsonb_build_object('content_type',r.content_type,'content_id',r.content_id,'target_id',target_id,'reason',reason_text));

 RETURN jsonb_build_object('success',true,'target_id',target_id,'warning_count',v_warning_count);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_moderation_decision(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_moderation_decision(uuid,uuid,text,text) TO service_role;
