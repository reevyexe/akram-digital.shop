
ALTER TABLE public.community_posts ADD COLUMN IF NOT EXISTS moderation_state text NOT NULL DEFAULT 'visible';
ALTER TABLE public.community_replies ADD COLUMN IF NOT EXISTS moderation_state text NOT NULL DEFAULT 'visible';
ALTER TABLE public.community_polls ADD COLUMN IF NOT EXISTS moderation_state text NOT NULL DEFAULT 'visible';
ALTER TABLE public.community_posts ALTER COLUMN moderation_state SET DEFAULT 'pending';
ALTER TABLE public.community_replies ALTER COLUMN moderation_state SET DEFAULT 'pending';
ALTER TABLE public.community_polls ALTER COLUMN moderation_state SET DEFAULT 'pending';

DO $constraints$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.community_posts'::regclass AND conname='community_posts_moderation_state_check') THEN
  ALTER TABLE public.community_posts ADD CONSTRAINT community_posts_moderation_state_check CHECK(moderation_state IN ('pending','visible','hidden'));
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.community_replies'::regclass AND conname='community_replies_moderation_state_check') THEN
  ALTER TABLE public.community_replies ADD CONSTRAINT community_replies_moderation_state_check CHECK(moderation_state IN ('pending','visible','hidden'));
 END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='public.community_polls'::regclass AND conname='community_polls_moderation_state_check') THEN
  ALTER TABLE public.community_polls ADD CONSTRAINT community_polls_moderation_state_check CHECK(moderation_state IN ('pending','visible','hidden'));
 END IF;
END;
$constraints$;

GRANT SELECT(moderation_state) ON public.community_posts,public.community_replies,public.community_polls TO anon,authenticated;
ALTER POLICY "public can read community posts" ON public.community_posts
 USING (moderation_state='visible' OR author_id=(SELECT auth.uid()) OR private.is_arena_admin());
ALTER POLICY "public can read community replies" ON public.community_replies
 USING (moderation_state='visible' OR author_id=(SELECT auth.uid()) OR private.is_arena_admin());
ALTER POLICY "public can read community polls" ON public.community_polls
 USING (
  (moderation_state='visible' OR created_by=(SELECT auth.uid()) OR private.is_arena_admin())
  AND ((NOT is_official) OR published_at IS NOT NULL OR private.is_arena_admin())
);

CREATE OR REPLACE FUNCTION private.set_community_content_moderation_state(p_content_type text,p_content_id uuid,p_state text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
BEGIN
 IF p_state NOT IN ('pending','visible','hidden') THEN RAISE EXCEPTION 'Invalid moderation state'; END IF;
 IF p_content_type='post' THEN UPDATE public.community_posts SET moderation_state=p_state WHERE id=p_content_id;
 ELSIF p_content_type='reply' THEN UPDATE public.community_replies SET moderation_state=p_state WHERE id=p_content_id;
 ELSIF p_content_type='poll' THEN UPDATE public.community_polls SET moderation_state=p_state WHERE id=p_content_id;
 ELSE RAISE EXCEPTION 'Invalid community content type'; END IF;
END;
$function$;
REVOKE ALL ON FUNCTION private.set_community_content_moderation_state(text,uuid,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION private.set_community_content_moderation_state(text,uuid,text) TO service_role;

CREATE OR REPLACE FUNCTION private.create_pending_moderation_inbox()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE author_id_value uuid;author_name text;existing_id uuid;body_text text;
BEGIN
 IF NEW.ai_status<>'pending' THEN RETURN NEW; END IF;
 IF NEW.content_type='post' THEN SELECT p.author_id INTO author_id_value FROM public.community_posts p WHERE p.id=NEW.content_id;
 ELSIF NEW.content_type='reply' THEN SELECT r.author_id INTO author_id_value FROM public.community_replies r WHERE r.id=NEW.content_id;
 ELSIF NEW.content_type='poll' THEN SELECT p.created_by INTO author_id_value FROM public.community_polls p WHERE p.id=NEW.content_id;
 END IF;
 SELECT p.display_name INTO author_name FROM public.players p WHERE p.id=author_id_value;
 body_text:=coalesce(author_name,'A player')||' · '||NEW.content_type||chr(10)||
  'Pending moderation report: '||NEW.id||chr(10)||
  'Automated moderation was unavailable or requested manual review. Review the content and record a decision.';
 SELECT i.id INTO existing_id FROM public.admin_inbox i
 WHERE i.category='moderation' AND i.title='Community content needs administrator review'
  AND i.reference_id=NEW.content_id AND i.status IN ('open','in_review')
 ORDER BY i.created_at DESC LIMIT 1 FOR UPDATE;
 IF existing_id IS NULL THEN
  INSERT INTO public.admin_inbox(category,title,body,reference_id)
  VALUES('moderation','Community content needs administrator review',body_text,NEW.content_id);
 ELSE UPDATE public.admin_inbox SET body=body_text WHERE id=existing_id;
 END IF;
 RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS moderation_report_create_admin_inbox ON public.moderation_reports;
CREATE TRIGGER moderation_report_create_admin_inbox AFTER INSERT ON public.moderation_reports
FOR EACH ROW WHEN (NEW.ai_status='pending') EXECUTE FUNCTION private.create_pending_moderation_inbox();

DO $patch$
DECLARE def text;old_block text;new_block text;
BEGIN
 def:=pg_get_functiondef('public.admin_moderation_decision(uuid,uuid,text,text)'::regprocedure);
 old_block:=$old$
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'moderation_'||p_decision,'moderation_report',r.id,
  jsonb_build_object('content_type',r.content_type,'content_id',r.content_id,'target_id',target_id,'reason',reason_text));
$old$;
 new_block:=$new$
 IF p_decision IN ('dismiss','warn') THEN
  PERFORM private.set_community_content_moderation_state(r.content_type,r.content_id,'visible');
 ELSIF p_decision='ban' THEN
  PERFORM private.set_community_content_moderation_state(r.content_type,r.content_id,'hidden');
 END IF;
 INSERT INTO public.admin_audit_log(admin_user_id,action,entity_type,entity_id,details)
 VALUES(p_admin_id,'moderation_'||p_decision,'moderation_report',r.id,
  jsonb_build_object('content_type',r.content_type,'content_id',r.content_id,'target_id',target_id,'reason',reason_text));
$new$;
 IF position(old_block in def)=0 THEN RAISE EXCEPTION 'Could not safely patch admin moderation decision'; END IF;
 EXECUTE replace(def,old_block,new_block);
END;
$patch$;

DO $patch$
DECLARE def text;old_block text;new_block text;
BEGIN
 def:=pg_get_functiondef('public.issue_first_community_warning(uuid,uuid,text)'::regprocedure);
 old_block:=$old$
 IF NOT FOUND THEN RAISE EXCEPTION 'Moderation report changed while issuing warning'; END IF;
 INSERT INTO public.admin_inbox(category,title,body,reference_id) VALUES('moderation','Automatic first warning issued',p_admin_message,r.content_id);
$old$;
 new_block:=$new$
 IF NOT FOUND THEN RAISE EXCEPTION 'Moderation report changed while issuing warning'; END IF;
 PERFORM private.set_community_content_moderation_state(r.content_type,r.content_id,'visible');
 INSERT INTO public.admin_inbox(category,title,body,reference_id) VALUES('moderation','Automatic first warning issued',p_admin_message,r.content_id);
$new$;
 IF position(old_block in def)=0 THEN RAISE EXCEPTION 'Could not safely patch automatic first warning'; END IF;
 EXECUTE replace(def,old_block,new_block);
END;
$patch$;
