-- UNISON v0.8.5.2 Music Wave Plus -- LAB only
BEGIN;
CREATE TABLE public.music_greetings (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 receiver_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 seen_at timestamptz,
 withdrawn_at timestamptz,
 CHECK(sender_id<>receiver_id)
);
CREATE UNIQUE INDEX music_greetings_active_pair ON public.music_greetings(sender_id,receiver_id) WHERE withdrawn_at IS NULL;
CREATE INDEX music_greetings_sender_time ON public.music_greetings(sender_id,created_at DESC);
CREATE INDEX music_greetings_receiver ON public.music_greetings(receiver_id);
ALTER TABLE public.music_greetings ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.music_greetings FROM PUBLIC,anon,authenticated;

CREATE FUNCTION public.send_music_greeting(target_id uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); greeting_id uuid;
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended('music-greetings:'||me::text,0));
 PERFORM public.lock_friend_pair(me,target_id);
 IF NOT public.friend_pair_allowed(me,target_id) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 SELECT id INTO greeting_id FROM public.music_greetings WHERE sender_id=me AND receiver_id=target_id AND withdrawn_at IS NULL;
 IF FOUND THEN RETURN greeting_id; END IF;
 IF EXISTS(SELECT 1 FROM public.music_greetings WHERE sender_id=me AND receiver_id=target_id AND created_at>clock_timestamp()-interval '24 hours')
 OR (SELECT count(*) FROM public.music_greetings WHERE sender_id=me AND created_at>clock_timestamp()-interval '24 hours')>=10
 THEN RAISE EXCEPTION 'Greeting rate limit'; END IF;
 INSERT INTO public.music_greetings(sender_id,receiver_id) VALUES(me,target_id) RETURNING id INTO greeting_id;
 RETURN greeting_id;
END;
$$;

CREATE FUNCTION public.cancel_music_greeting(target_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 UPDATE public.music_greetings SET withdrawn_at=clock_timestamp()
 WHERE sender_id=me AND receiver_id=target_id AND withdrawn_at IS NULL;
END;
$$;

CREATE FUNCTION public.get_music_greetings()
RETURNS TABLE(greeting_id uuid,user_id uuid,display_name text,direction text,sent_at timestamptz,is_seen boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT g.id,p.id,p.display_name,
 CASE WHEN g.sender_id=auth.uid() THEN 'outgoing' ELSE 'incoming' END,
 g.created_at,
 CASE WHEN g.receiver_id=auth.uid() THEN g.seen_at IS NOT NULL ELSE NULL::boolean END
 FROM public.music_greetings g
 JOIN public.profiles p ON p.id=CASE WHEN g.sender_id=auth.uid() THEN g.receiver_id ELSE g.sender_id END
 JOIN public.profiles me ON me.id=auth.uid()
 WHERE (g.sender_id=auth.uid() OR g.receiver_id=auth.uid())
 AND g.withdrawn_at IS NULL AND p.is_discoverable AND me.is_discoverable
 AND NOT EXISTS(SELECT 1 FROM public.user_blocks b WHERE
 (b.user_id=auth.uid() AND b.blocked_user_id=p.id) OR
 (b.user_id=p.id AND b.blocked_user_id=auth.uid()))
 ORDER BY g.created_at DESC;
$$;

CREATE FUNCTION public.mark_music_greeting_seen(target_greeting_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); peer uuid; changed integer;
BEGIN
 IF me IS NULL OR target_greeting_id IS NULL THEN RETURN false; END IF;
 SELECT sender_id INTO peer FROM public.music_greetings WHERE id=target_greeting_id AND receiver_id=me AND withdrawn_at IS NULL;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM public.lock_friend_pair(me,peer);
 IF NOT public.friend_pair_allowed(me,peer) THEN RETURN false; END IF;
 UPDATE public.music_greetings SET seen_at=coalesce(seen_at,clock_timestamp())
 WHERE id=target_greeting_id AND receiver_id=me AND withdrawn_at IS NULL;
 GET DIAGNOSTICS changed=ROW_COUNT;
 RETURN changed=1;
END;
$$;

CREATE FUNCTION public.clear_blocked_greetings()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 UPDATE public.music_greetings SET withdrawn_at=clock_timestamp()
 WHERE withdrawn_at IS NULL AND
 ((sender_id=NEW.user_id AND receiver_id=NEW.blocked_user_id)
 OR (sender_id=NEW.blocked_user_id AND receiver_id=NEW.user_id));
 RETURN NEW;
END;
$$;
CREATE TRIGGER music_shield_clear_greetings AFTER INSERT ON public.user_blocks
 FOR EACH ROW EXECUTE FUNCTION public.clear_blocked_greetings();
REVOKE ALL ON FUNCTION public.send_music_greeting(uuid),public.cancel_music_greeting(uuid),public.get_music_greetings(),public.mark_music_greeting_seen(uuid),public.clear_blocked_greetings() FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.send_music_greeting(uuid),public.cancel_music_greeting(uuid),public.get_music_greetings(),public.mark_music_greeting_seen(uuid) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
