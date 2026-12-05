-- UNISON v0.8.5.1 Smart Notifications (LAB first)
BEGIN;
ALTER TABLE public.music_waves
 ADD COLUMN IF NOT EXISTS mutual_seen_at timestamptz;
-- A deleted wave ends the current mutual event. Reset the surviving wave.
CREATE OR REPLACE FUNCTION public.reset_mutual_wave_seen()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
BEGIN
 UPDATE public.music_waves
 SET mutual_seen_at=NULL
 WHERE sender_id=OLD.receiver_id AND receiver_id=OLD.sender_id;
 RETURN OLD;
END;
$$;
DROP TRIGGER IF EXISTS reset_mutual_wave_seen ON public.music_waves;
CREATE TRIGGER reset_mutual_wave_seen AFTER DELETE ON public.music_waves
 FOR EACH ROW EXECUTE FUNCTION public.reset_mutual_wave_seen();
REVOKE ALL ON FUNCTION public.reset_mutual_wave_seen() FROM PUBLIC,anon,authenticated;
-- Preserve old RPC for existing clients; new RPC includes event identity and read state.
CREATE OR REPLACE FUNCTION public.get_music_waves_v2()
RETURNS TABLE(user_id uuid,display_name text,is_mutual boolean,sent_at timestamptz,mutual_at timestamptz,is_seen boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path='' AS $$
 SELECT w.user_id,w.display_name,w.is_mutual,w.sent_at,
 CASE WHEN w.is_mutual THEN greatest(w.sent_at,r.created_at) END,
 CASE WHEN w.is_mutual THEN coalesce(o.mutual_seen_at>=greatest(w.sent_at,r.created_at),false) ELSE false END
 FROM public.get_music_waves() w
 JOIN public.music_waves o ON o.sender_id=auth.uid() AND o.receiver_id=w.user_id
 LEFT JOIN public.music_waves r ON r.sender_id=w.user_id AND r.receiver_id=auth.uid() AND w.is_mutual;
$$;
CREATE OR REPLACE FUNCTION public.mark_mutual_wave_seen(target_id uuid,event_at timestamptz)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid(); changed integer;
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id OR event_at IS NULL THEN RETURN false; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 UPDATE public.music_waves o SET mutual_seen_at=greatest(clock_timestamp(),event_at)
 WHERE o.sender_id=me AND o.receiver_id=target_id
 AND EXISTS(SELECT 1 FROM public.get_music_waves_v2() w WHERE w.user_id=target_id AND w.is_mutual AND w.mutual_at=event_at);
 GET DIAGNOSTICS changed=ROW_COUNT;
 RETURN changed=1;
END;
$$;
-- Serialize wave changes with existing block/friend pair lock.
CREATE OR REPLACE FUNCTION public.send_music_wave(target_id uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF me IS NULL OR target_id IS NULL OR me=target_id THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 IF NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=me AND is_discoverable=true)
 OR NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=target_id AND is_discoverable=true)
 OR EXISTS(SELECT 1 FROM public.user_blocks b WHERE (b.user_id=me AND b.blocked_user_id=target_id) OR (b.user_id=target_id AND b.blocked_user_id=me)) THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 INSERT INTO public.music_waves(sender_id,receiver_id,created_at) VALUES(me,target_id,clock_timestamp()) ON CONFLICT DO NOTHING;
 RETURN EXISTS(SELECT 1 FROM public.music_waves w WHERE w.sender_id=target_id AND w.receiver_id=me);
END;
$$;
CREATE OR REPLACE FUNCTION public.cancel_music_wave(target_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path='' AS $$
DECLARE me uuid:=auth.uid();
BEGIN
 IF me IS NULL THEN RAISE EXCEPTION 'Action unavailable'; END IF;
 IF target_id IS NULL OR target_id=me THEN RETURN; END IF;
 PERFORM public.lock_friend_pair(me,target_id);
 DELETE FROM public.music_waves WHERE sender_id=me AND receiver_id=target_id;
END;
$$;
REVOKE ALL ON FUNCTION public.get_music_waves_v2(),public.mark_mutual_wave_seen(uuid,timestamptz) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION public.get_music_waves_v2(),public.mark_mutual_wave_seen(uuid,timestamptz) TO authenticated;
NOTIFY pgrst,'reload schema';
COMMIT;
