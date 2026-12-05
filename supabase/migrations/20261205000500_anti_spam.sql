-- UNISON v0.8.7.1 Anti-Spam -- LAB first
BEGIN;
CREATE TABLE public.music_rate_events (
 actor_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 target_id uuid NOT NULL,
 action text NOT NULL CHECK (action IN ('chat','friend','wave')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX music_rate_events_actor_idx ON public.music_rate_events(actor_id,action,created_at);
ALTER TABLE public.music_rate_events ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.music_rate_events FROM PUBLIC,anon,authenticated;
CREATE FUNCTION public.consume_music_rate(actor uuid,target uuid,kind text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE ts timestamptz; daily_limit integer;
BEGIN
 IF actor IS NULL OR actor IS DISTINCT FROM auth.uid() OR target IS NULL OR actor=target OR kind NOT IN ('chat','friend','wave') OR kind IS NULL THEN
  RAISE EXCEPTION 'Action unavailable';
 END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('music-rate:'||actor::text||':'||kind,0));
 ts:=clock_timestamp();
 daily_limit:=CASE kind WHEN 'chat' THEN 500 WHEN 'friend' THEN 20 ELSE 50 END;
 DELETE FROM public.music_rate_events WHERE actor_id=actor AND action=kind AND created_at<=ts-interval '24 hours';
 IF (SELECT count(*) FROM public.music_rate_events WHERE actor_id=actor AND action=kind AND created_at>ts-interval '24 hours')>=daily_limit
 OR (kind='chat' AND (SELECT count(*) FROM public.music_rate_events WHERE actor_id=actor AND action=kind AND created_at>ts-interval '1 minute')>=30)
 OR (kind='friend' AND EXISTS(SELECT 1 FROM public.music_rate_events WHERE actor_id=actor AND action=kind AND target_id=target AND created_at>ts-interval '24 hours'))
 THEN RAISE EXCEPTION 'Music rate limit'; END IF;
 INSERT INTO public.music_rate_events(actor_id,target_id,action,created_at) VALUES(actor,target,kind,ts);
END; $$;
CREATE OR REPLACE FUNCTION public.send_music_message(target_id uuid,message_body text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); new_id uuid; msg text:=btrim(message_body); card jsonb;
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF msg IS NULL OR msg !~ '[^[:space:]]' OR char_length(msg) NOT BETWEEN 1 AND 2000 OR msg='[UNISON_DELETED]' THEN RAISE EXCEPTION 'Invalid message'; END IF;
 IF left(msg,16)='UNISON_SHARE_V1:' THEN
  BEGIN card:=substring(msg FROM 17)::jsonb; EXCEPTION WHEN invalid_text_representation THEN RAISE EXCEPTION 'Invalid message'; END;
  IF jsonb_typeof(card) IS DISTINCT FROM 'object'
   OR coalesce(card->>'type','') NOT IN ('artist','recording','release-group')
   OR jsonb_typeof(card->'id') IS DISTINCT FROM 'string'
   OR coalesce(card->>'id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   OR jsonb_typeof(card->'title') IS DISTINCT FROM 'string'
   OR coalesce(card->>'title','') !~ '[^[:space:]]' OR char_length(card->>'title')>250
   OR jsonb_typeof(card->'artist') IS DISTINCT FROM 'string' OR char_length(card->>'artist')>250
   OR jsonb_typeof(card->'comment') IS DISTINCT FROM 'string' OR char_length(card->>'comment')>1000
  THEN RAISE EXCEPTION 'Invalid message'; END IF;
 END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 IF NOT public.chat_pair_allowed(me,target_id) THEN RAISE EXCEPTION 'Chat unavailable'; END IF;
 PERFORM public.consume_music_rate(me,target_id,'chat');
 INSERT INTO public.music_messages(sender_id,receiver_id,body) VALUES(me,target_id,msg) RETURNING id INTO new_id;
 RETURN new_id;
END; $$;
CREATE OR REPLACE FUNCTION public.send_friend_request(target_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 IF NOT public.friend_pair_allowed(me,target_id) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF EXISTS(SELECT 1 FROM public.music_friends WHERE (sender_id=me AND receiver_id=target_id) OR (sender_id=target_id AND receiver_id=me)) THEN RETURN; END IF;
 PERFORM public.consume_music_rate(me,target_id,'friend');
 INSERT INTO public.music_friends(sender_id,receiver_id) VALUES(me,target_id) ON CONFLICT DO NOTHING;
END; $$;
CREATE OR REPLACE FUNCTION public.send_music_wave(target_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 IF NOT public.friend_pair_allowed(me,target_id) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.music_waves WHERE sender_id=me AND receiver_id=target_id) THEN
  PERFORM public.consume_music_rate(me,target_id,'wave');
  INSERT INTO public.music_waves(sender_id,receiver_id,created_at) VALUES(me,target_id,clock_timestamp()) ON CONFLICT DO NOTHING;
 END IF;
 RETURN EXISTS(SELECT 1 FROM public.music_waves WHERE sender_id=target_id AND receiver_id=me);
END; $$;
REVOKE ALL ON FUNCTION public.consume_music_rate(uuid,uuid,text),public.send_music_message(uuid,text),public.send_friend_request(uuid),public.send_music_wave(uuid) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.send_music_message(uuid,text),public.send_friend_request(uuid),public.send_music_wave(uuid) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
