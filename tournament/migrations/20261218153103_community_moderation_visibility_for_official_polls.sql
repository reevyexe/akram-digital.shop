
DO $patch$
DECLARE def text;old_block text;new_block text;
BEGIN
 def:=pg_get_functiondef('public.admin_manage_operation(uuid,text,jsonb)'::regprocedure);
 old_block:=$old$
  INSERT INTO public.community_polls(created_by,question,is_official,is_closed,published_at)
  VALUES(p_admin_id,question_text,true,false,CASE WHEN coalesce((p_payload->>'publish')::boolean,true) THEN clock_timestamp() ELSE NULL END)
  RETURNING id INTO item_id;
$old$;
 new_block:=$new$
  INSERT INTO public.community_polls(created_by,question,is_official,is_closed,published_at,moderation_state)
  VALUES(p_admin_id,question_text,true,false,CASE WHEN coalesce((p_payload->>'publish')::boolean,true) THEN clock_timestamp() ELSE NULL END,'visible')
  RETURNING id INTO item_id;
$new$;
 IF position(old_block in def)=0 THEN RAISE EXCEPTION 'Could not safely patch official poll moderation visibility'; END IF;
 EXECUTE replace(def,old_block,new_block);
END;
$patch$;
