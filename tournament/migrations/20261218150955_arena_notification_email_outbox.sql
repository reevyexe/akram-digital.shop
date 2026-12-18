
ALTER TABLE public.arena_draw_email_outbox ADD COLUMN IF NOT EXISTS reference_id uuid;
ALTER TABLE public.arena_draw_email_outbox DROP CONSTRAINT IF EXISTS arena_draw_email_outbox_tournament_id_user_id_event_type_key;
CREATE UNIQUE INDEX IF NOT EXISTS arena_draw_email_outbox_event_ref_uidx
 ON public.arena_draw_email_outbox(tournament_id,user_id,event_type,reference_id)
 WHERE reference_id IS NOT NULL;

CREATE OR REPLACE FUNCTION private.arena_html_escape(value text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path TO ''
AS $function$
 SELECT replace(replace(replace(replace(replace(coalesce(value,''),'&','&amp;'),'<','&lt;'),'>','&gt;'),'"','&quot;'),chr(39),'&#39;');
$function$;

CREATE OR REPLACE FUNCTION private.enqueue_arena_email_from_notification()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO ''
AS $function$
DECLARE recipient text;tournament_id_value uuid;fixture record;own_name text;own_group text;
 all_groups_html text;subject_value text;body_value text;
BEGIN
 IF NEW.event_type='group_draw_published' THEN
  tournament_id_value:=NEW.reference_id;
  SELECT p.email,p.display_name,g.name INTO recipient,own_name,own_group
  FROM public.players p LEFT JOIN public.groups g ON g.id=p.group_id
  WHERE p.id=NEW.user_id AND p.email_verified IS TRUE;
  IF recipient IS NULL THEN RETURN NEW; END IF;
  SELECT string_agg('<li><strong>'||private.arena_html_escape(g.name)||'</strong>: '||
   coalesce((SELECT string_agg(private.arena_html_escape(p.display_name),', ' ORDER BY p.display_name)
    FROM public.players p WHERE p.group_id=g.id), '')||'</li>','' ORDER BY g.name)
  INTO all_groups_html FROM public.groups g WHERE g.tournament_id=tournament_id_value;
  subject_value:='Reevyexe Arena — your group draw is ready';
  body_value:='<div style="font-family:Arial,sans-serif;max-width:640px;margin:auto;color:#172033">'||
   '<h1 style="color:#1265a8">Reevyexe Arena</h1><h2>The group draw is official</h2>'||
   '<p>Hello '||private.arena_html_escape(own_name)||', the 16-player draw is complete.</p>'||
   '<p><strong>Your group: '||private.arena_html_escape(coalesce(own_group,'Assigned'))||'</strong></p>'||
   '<h3>All groups</h3><ul>'||coalesce(all_groups_html,'')||'</ul>'||
   '<p>Your 24 group-stage fixtures are available in the Arena.</p>'||
   '<p><a href="https://reevyexe.store/tournament/fixtures.html">Open the fixture centre</a></p>'||
   '<p>All times use Algeria time (GMT+1).</p></div>';
  INSERT INTO public.arena_draw_email_outbox(tournament_id,user_id,recipient_email,event_type,reference_id,subject,html_body)
  VALUES(tournament_id_value,NEW.user_id,recipient,'group_draw_published',tournament_id_value,subject_value,body_value)
  ON CONFLICT DO NOTHING;
 ELSIF NEW.event_type='fixture_published' THEN
  SELECT m.tournament_id AS tournament_id,
   CASE WHEN NEW.user_id=m.player_1 THEN coalesce(m.player_2_name_snapshot,p2.display_name)
        ELSE coalesce(m.player_1_name_snapshot,p1.display_name) END AS opponent_name
  INTO fixture
  FROM public.matches m LEFT JOIN public.players p1 ON p1.id=m.player_1 LEFT JOIN public.players p2 ON p2.id=m.player_2
  WHERE m.id=NEW.reference_id AND NEW.user_id IN (m.player_1,m.player_2);
  IF fixture.tournament_id IS NULL THEN RETURN NEW; END IF;
  SELECT p.email,p.display_name INTO recipient,own_name FROM public.players p
  WHERE p.id=NEW.user_id AND p.email_verified IS TRUE;
  IF recipient IS NULL THEN RETURN NEW; END IF;
  subject_value:='Reevyexe Arena — your next fixture is ready';
  body_value:='<div style="font-family:Arial,sans-serif;max-width:640px;margin:auto;color:#172033">'||
   '<h1 style="color:#1265a8">Reevyexe Arena</h1><h2>Your next fixture is ready</h2>'||
   '<p>Hello '||private.arena_html_escape(own_name)||', your opponent is '||
   private.arena_html_escape(fixture.opponent_name)||'.</p>'||
   '<p>Your 12-hour preparation period has started. Contact your opponent through the Instagram link on the fixture page.</p>'||
   '<p><a href="https://reevyexe.store/tournament/fixtures.html">Open the fixture centre</a></p>'||
   '<p>All times use Algeria time (GMT+1).</p></div>';
  INSERT INTO public.arena_draw_email_outbox(tournament_id,user_id,recipient_email,event_type,reference_id,subject,html_body)
  VALUES(fixture.tournament_id,NEW.user_id,recipient,'fixture_published',NEW.reference_id,subject_value,body_value)
  ON CONFLICT DO NOTHING;
 END IF;
 RETURN NEW;
END;
$function$;
DROP TRIGGER IF EXISTS arena_notification_email_outbox ON public.arena_notifications;
CREATE TRIGGER arena_notification_email_outbox AFTER INSERT ON public.arena_notifications
FOR EACH ROW EXECUTE FUNCTION private.enqueue_arena_email_from_notification();
