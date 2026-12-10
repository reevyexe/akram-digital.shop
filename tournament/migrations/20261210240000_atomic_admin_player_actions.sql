CREATE OR REPLACE FUNCTION public.admin_player_action(
 p_admin_id uuid,
 p_target_id uuid,
 p_decision text,
 p_reason text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $$
DECLARE
 p public.players%ROWTYPE;
 v_warning_count smallint;
 reason_text text:=left(coalesce(p_reason,'Administrator decision'),500);
 now_at timestamptz:=clock_timestamp();
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.tournament_admins
  WHERE user_id=p_admin_id AND role='owner'
 ) THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;
 IF p_decision NOT IN ('warn','ban') THEN
  RETURN jsonb_build_object('success',false,'status',400,'message','Choose warn or ban.');
 END IF;

 SELECT * INTO p FROM public.players WHERE id=p_target_id FOR UPDATE;
 IF NOT FOUND THEN
  RETURN jsonb_build_object('success',false,'status',404,'message','Player not found.');
 END IF;
 IF p.status NOT IN ('registered','active','waitlisted') OR p.is_banned THEN
  RETURN jsonb_build_object('success',false,'status',409,'message','The player is no longer eligible for this action.');
 END IF;

 IF p_decision='warn' THEN
  UPDATE public.players
  SET warning_count=least(warning_count::integer+1,32767)::smallint
  WHERE id=p_target_id AND status IN ('registered','active','waitlisted') AND NOT is_banned
  RETURNING warning_count INTO v_warning_count;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('success',false,'status',409,'message','The player is no longer eligible for a warning.');
  END IF;
  INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
  VALUES(p_target_id,'arena_warning','Reevyexe Arena warning',reason_text,'/tournament/rules.html',p_target_id);
 ELSE
  UPDATE public.players
  SET is_banned=true,banned_at=now_at,ban_reason=reason_text,status='disqualified'
  WHERE id=p_target_id AND NOT is_banned;
  IF NOT FOUND THEN
   RETURN jsonb_build_object('success',false,'status',409,'message','The player is already banned or is no longer eligible.');
  END IF;
  INSERT INTO public.arena_notifications(user_id,event_type,title,body,href,reference_id)
  VALUES(p_target_id,'account_banned','Arena account restricted',
   'Your Arena account has been restricted by an administrator. Contact the organiser if you believe this is a mistake.',
   '/tournament/',p_target_id);
 END IF;

 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'player_'||p_decision,'player',p_target_id,
  jsonb_build_object('reason',reason_text,'warning_count',v_warning_count));
 RETURN jsonb_build_object('success',true,'decision',p_decision,'warning_count',v_warning_count);
END;
$$;

REVOKE ALL ON FUNCTION public.admin_player_action(uuid,uuid,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_player_action(uuid,uuid,text,text) TO service_role;
