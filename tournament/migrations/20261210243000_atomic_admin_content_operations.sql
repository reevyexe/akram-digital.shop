CREATE OR REPLACE FUNCTION public.admin_manage_operation(
 p_admin_id uuid,
 p_action text,
 p_payload jsonb
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path=''
AS $$
DECLARE
 item_id uuid;
 item jsonb;
 title_text text;
 body_text text;
 question_text text;
 status_text text;
 start_at timestamptz;
 pinned boolean;
 option_count integer;
BEGIN
 IF NOT EXISTS (
  SELECT 1 FROM public.tournament_admins
  WHERE user_id=p_admin_id AND role='owner'
 ) THEN
  RAISE EXCEPTION 'Owner access required' USING ERRCODE='42501';
 END IF;

 IF p_action='pin_post' THEN
  item_id:=nullif(p_payload->>'post_id','')::uuid;
  pinned:=coalesce((p_payload->>'pinned')::boolean,false);
  UPDATE public.community_posts
  SET is_pinned=pinned,pinned_at=CASE WHEN pinned THEN clock_timestamp() ELSE NULL END,
      pinned_by=CASE WHEN pinned THEN p_admin_id ELSE NULL END
  WHERE id=item_id RETURNING id INTO item_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','Community post not found.'); END IF;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,CASE WHEN pinned THEN 'pin_community_post' ELSE 'unpin_community_post' END,'community_post',item_id,'{}'::jsonb);
  RETURN jsonb_build_object('success',true,'post_id',item_id,'pinned',pinned);

 ELSIF p_action IN ('publish_announcement','publish_newsletter') THEN
  title_text:=btrim(coalesce(p_payload->>'title',''));
  body_text:=btrim(coalesce(p_payload->>'body',''));
  IF char_length(title_text)<3 OR char_length(title_text)>180 OR char_length(body_text)<1
     OR (p_action='publish_announcement' AND char_length(body_text)>8000)
     OR (p_action='publish_newsletter' AND char_length(body_text)>12000) THEN
   RETURN jsonb_build_object('success',false,'status',400,'message','Enter a valid title and body within the allowed length.');
  END IF;
  IF p_action='publish_announcement' THEN
   INSERT INTO public.official_announcements(author_id,title,body,published_at)
   VALUES(p_admin_id,title_text,body_text,CASE WHEN coalesce((p_payload->>'publish')::boolean,true) THEN clock_timestamp() ELSE NULL END)
   RETURNING id INTO item_id;
   SELECT to_jsonb(x) INTO item FROM public.official_announcements x WHERE id=item_id;
  ELSE
   INSERT INTO public.arena_newsletters(author_id,title,body,published_at)
   VALUES(p_admin_id,title_text,body_text,CASE WHEN coalesce((p_payload->>'publish')::boolean,true) THEN clock_timestamp() ELSE NULL END)
   RETURNING id INTO item_id;
   SELECT to_jsonb(x) INTO item FROM public.arena_newsletters x WHERE id=item_id;
  END IF;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,p_action,CASE WHEN p_action='publish_announcement' THEN 'official_announcements' ELSE 'arena_newsletters' END,item_id,
   jsonb_build_object('title',title_text,'published',coalesce((p_payload->>'publish')::boolean,true)));
  RETURN jsonb_build_object('success',true,'item',item);

 ELSIF p_action='create_official_poll' THEN
  question_text:=btrim(coalesce(p_payload->>'question',''));
  IF jsonb_typeof(p_payload->'options') IS DISTINCT FROM 'array' THEN
   RETURN jsonb_build_object('success',false,'status',400,'message','A poll requires between 2 and 5 options.');
  END IF;
  SELECT count(*) INTO option_count FROM jsonb_array_elements(p_payload->'options');
  IF char_length(question_text)<5 OR char_length(question_text)>240 OR option_count<2 OR option_count>5
     OR EXISTS(SELECT 1 FROM jsonb_array_elements_text(p_payload->'options') x(value)
       WHERE char_length(btrim(value))<1 OR char_length(btrim(value))>120)
     OR (SELECT count(DISTINCT lower(btrim(value))) FROM jsonb_array_elements_text(p_payload->'options') x(value))<>option_count THEN
   RETURN jsonb_build_object('success',false,'status',400,'message','Enter a question and 2–5 distinct options of up to 120 characters.');
  END IF;
  INSERT INTO public.community_polls(created_by,question,is_official,is_closed,published_at)
  VALUES(p_admin_id,question_text,true,false,CASE WHEN coalesce((p_payload->>'publish')::boolean,true) THEN clock_timestamp() ELSE NULL END)
  RETURNING id INTO item_id;
  INSERT INTO public.community_poll_options(poll_id,option_text,sort_order)
  SELECT item_id,btrim(value),ordinality::integer-1
  FROM jsonb_array_elements_text(p_payload->'options') WITH ORDINALITY AS x(value,ordinality);
  SELECT to_jsonb(x) INTO item FROM public.community_polls x WHERE id=item_id;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,'create_official_poll','community_poll',item_id,jsonb_build_object('question',question_text));
  RETURN jsonb_build_object('success',true,'poll',item);

 ELSIF p_action='resolve_inbox' THEN
  item_id:=nullif(p_payload->>'inbox_id','')::uuid;
  status_text:=coalesce(nullif(p_payload->>'status',''),'resolved');
  IF status_text NOT IN ('resolved','dismissed','in_review') THEN
   RETURN jsonb_build_object('success',false,'status',400,'message','Invalid inbox status.');
  END IF;
  UPDATE public.admin_inbox
  SET status=status_text,
      resolved_at=CASE WHEN status_text IN ('resolved','dismissed') THEN clock_timestamp() ELSE NULL END,
      resolved_by=p_admin_id
  WHERE id=item_id RETURNING id INTO item_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','Admin inbox item not found.'); END IF;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,'resolve_admin_inbox','admin_inbox',item_id,jsonb_build_object('status',status_text));
  RETURN jsonb_build_object('success',true,'status',status_text);

 ELSIF p_action='set_tournament_start' THEN
  item_id:=nullif(p_payload->>'tournament_id','')::uuid;
  start_at:=nullif(p_payload->>'scheduled_start_at','')::timestamptz;
  IF item_id IS NULL OR start_at IS NULL THEN
   RETURN jsonb_build_object('success',false,'status',400,'message','Choose a valid tournament start date and time.');
  END IF;
  UPDATE public.tournaments
  SET scheduled_start_at=start_at,starts_on=(start_at AT TIME ZONE 'Africa/Algiers')::date,timezone='Africa/Algiers'
  WHERE id=item_id RETURNING id INTO item_id;
  IF NOT FOUND THEN RETURN jsonb_build_object('success',false,'status',404,'message','Tournament not found.'); END IF;
  INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
  VALUES(p_admin_id,'set_tournament_start','tournament',item_id,jsonb_build_object('scheduled_start_at',start_at));
  RETURN jsonb_build_object('success',true,'scheduled_start_at',start_at);
 END IF;

 RETURN jsonb_build_object('success',false,'status',400,'message','Unsupported administrator operation.');
END;
$$;

REVOKE ALL ON FUNCTION public.admin_manage_operation(uuid,text,jsonb) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.admin_manage_operation(uuid,text,jsonb) TO service_role;
