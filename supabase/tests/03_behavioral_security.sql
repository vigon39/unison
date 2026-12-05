-- LAB only. Run as postgres in SQL Editor. All fixture changes roll back.
BEGIN;
CREATE TEMP TABLE audit_results(test text,result text) ON COMMIT DROP;
CREATE TEMP TABLE audit_ids(key text PRIMARY KEY,id uuid NOT NULL) ON COMMIT DROP;
INSERT INTO audit_ids SELECT 'a',id FROM auth.users WHERE email='alex-lab@example.com';
INSERT INTO audit_ids SELECT 'b',id FROM auth.users WHERE email='mila-lab@example.com';
DO $$ BEGIN
 IF (SELECT count(*) FROM audit_ids)<>2 OR (SELECT count(*) FROM public.profiles WHERE id IN (SELECT id FROM audit_ids))<>2 THEN RAISE EXCEPTION 'Two LAB profiles required'; END IF;
END $$;
GRANT SELECT ON audit_ids TO authenticated;
GRANT INSERT ON audit_results TO authenticated;
-- Reset only relationships between these two test accounts.
DELETE FROM public.user_blocks WHERE user_id IN (SELECT id FROM audit_ids) AND blocked_user_id IN (SELECT id FROM audit_ids);
DELETE FROM public.hidden_profiles WHERE user_id IN (SELECT id FROM audit_ids) AND hidden_user_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_waves WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_greetings WHERE sender_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_friends WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
UPDATE public.profiles SET is_discoverable=true WHERE id IN (SELECT id FROM audit_ids);
UPDATE public.music_dna SET share_live_dna=false WHERE user_id IN (SELECT id FROM audit_ids);
-- Test with actual authenticated role and simulated JWT subject.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE key='a'),true);
DO $$
DECLARE b uuid:=(SELECT id FROM audit_ids WHERE key='b'); n integer; g uuid;
BEGIN
 INSERT INTO audit_results VALUES ('01 own profile readable',CASE WHEN EXISTS(SELECT 1 FROM public.profiles WHERE id=auth.uid()) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('02 foreign profile direct read denied',CASE WHEN NOT EXISTS(SELECT 1 FROM public.profiles WHERE id=b) THEN 'PASS' ELSE 'FAIL' END);
 UPDATE public.music_dna SET favorite_song='AUDIT' WHERE user_id=b; GET DIAGNOSTICS n=ROW_COUNT;
 INSERT INTO audit_results VALUES ('03 foreign DNA update denied',CASE WHEN n=0 THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('04 foreign DNA direct read denied',CASE WHEN NOT EXISTS(SELECT 1 FROM public.music_dna WHERE user_id=b) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('05 private Live DNA unavailable',CASE WHEN public.get_shared_live_dna(b) IS NULL THEN 'PASS' ELSE 'FAIL' END);
 BEGIN PERFORM 1 FROM public.music_messages; INSERT INTO audit_results VALUES ('06 direct chat read denied','FAIL'); EXCEPTION WHEN insufficient_privilege THEN INSERT INTO audit_results VALUES ('06 direct chat read denied','PASS'); END;
 BEGIN PERFORM 1 FROM public.user_reports; INSERT INTO audit_results VALUES ('07 direct reports read denied','FAIL'); EXCEPTION WHEN insufficient_privilege THEN INSERT INTO audit_results VALUES ('07 direct reports read denied','PASS'); END;
 BEGIN PERFORM public.send_music_message(b,'AUDIT'); INSERT INTO audit_results VALUES ('08 chat without friendship denied','FAIL'); EXCEPTION WHEN raise_exception THEN INSERT INTO audit_results VALUES ('08 chat without friendship denied',CASE WHEN SQLERRM='Chat unavailable' THEN 'PASS' ELSE 'FAIL' END); END;
 INSERT INTO audit_results VALUES ('09 first secret wave not mutual',CASE WHEN public.send_music_wave(b)=false THEN 'PASS' ELSE 'FAIL' END);
 g:=public.send_music_greeting(b);
 INSERT INTO audit_results VALUES ('10 duplicate greeting idempotent',CASE WHEN public.send_music_greeting(b)=g THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('11 sender cannot mark recipient read',CASE WHEN NOT public.mark_music_greeting_seen(g) THEN 'PASS' ELSE 'FAIL' END);
END $$;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE key='b'),true);
DO $$
DECLARE a uuid:=(SELECT id FROM audit_ids WHERE key='a'); g uuid; event timestamptz;
BEGIN
 INSERT INTO audit_results VALUES ('12 secret incoming wave invisible',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id=a) THEN 'PASS' ELSE 'FAIL' END);
 SELECT greeting_id INTO g FROM public.get_music_greetings() WHERE user_id=a AND direction='incoming' AND NOT is_seen;
 INSERT INTO audit_results VALUES ('13 open greeting visible and unread',CASE WHEN g IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('14 recipient marks greeting seen',CASE WHEN public.mark_music_greeting_seen(g) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('15 read state saved',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_greetings() WHERE greeting_id=g AND is_seen) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('16 reciprocal secret wave mutual',CASE WHEN public.send_music_wave(a) THEN 'PASS' ELSE 'FAIL' END);
 SELECT mutual_at INTO event FROM public.get_music_waves_v2() WHERE user_id=a AND is_mutual;
 INSERT INTO audit_results VALUES ('17 mark mutual seen',CASE WHEN public.mark_mutual_wave_seen(a,event) THEN 'PASS' ELSE 'FAIL' END);
 PERFORM public.send_friend_request(a);
END $$;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE key='a'),true);
DO $$
DECLARE b uuid:=(SELECT id FROM audit_ids WHERE key='b'); m uuid;
BEGIN
 INSERT INTO audit_results VALUES ('18 mutual read state independent',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id=b AND is_mutual AND NOT is_seen) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('19 recipient read state private from sender',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_greetings() WHERE user_id=b AND direction='outgoing' AND is_seen IS NULL) THEN 'PASS' ELSE 'FAIL' END);
 PERFORM public.accept_friend_request(b);
 m:=public.send_music_message(b,'UNISON AUDIT FIXTURE');
 INSERT INTO audit_results VALUES ('20 friends can send chat',CASE WHEN m IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);
 PERFORM public.cancel_music_greeting(b);
 BEGIN PERFORM public.send_music_greeting(b); INSERT INTO audit_results VALUES ('21 resend cooldown enforced','FAIL'); EXCEPTION WHEN raise_exception THEN INSERT INTO audit_results VALUES ('21 resend cooldown enforced',CASE WHEN SQLERRM='Greeting rate limit' THEN 'PASS' ELSE 'FAIL' END); END;
 PERFORM public.cancel_music_wave(b);
 PERFORM public.send_music_wave(b);
 INSERT INTO audit_results VALUES ('22 new mutual event unread',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id=b AND is_mutual AND NOT is_seen) THEN 'PASS' ELSE 'FAIL' END);
END $$;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE key='b'),true);
DO $$
DECLARE a uuid:=(SELECT id FROM audit_ids WHERE key='a');
BEGIN
 INSERT INTO audit_results VALUES ('23 new mutual resets other recipient',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id=a AND is_mutual AND NOT is_seen) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('24 recipient sees test message',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_messages(a) WHERE body='UNISON AUDIT FIXTURE') THEN 'PASS' ELSE 'FAIL' END);
 PERFORM public.send_music_greeting(a);
 INSERT INTO public.user_blocks(user_id,blocked_user_id) VALUES(auth.uid(),a);
 INSERT INTO audit_results VALUES ('25 block removes greetings',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_greetings() WHERE user_id=a) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('26 block removes mutual waves',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id=a) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('27 block removes friendship',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_friends() WHERE user_id=a) THEN 'PASS' ELSE 'FAIL' END);
END $$;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE key='a'),true);
DO $$
DECLARE b uuid:=(SELECT id FROM audit_ids WHERE key='b');
BEGIN
 INSERT INTO audit_results VALUES ('28 reverse block excludes discovery',CASE WHEN NOT EXISTS(SELECT 1 FROM public.discover_people() WHERE user_id=b) THEN 'PASS' ELSE 'FAIL' END);
 BEGIN PERFORM public.send_music_greeting(b); INSERT INTO audit_results VALUES ('29 blocked greeting denied','FAIL'); EXCEPTION WHEN raise_exception THEN INSERT INTO audit_results VALUES ('29 blocked greeting denied',CASE WHEN SQLERRM='Action unavailable' THEN 'PASS' ELSE 'FAIL' END); END;
 BEGIN PERFORM public.get_music_messages(b); INSERT INTO audit_results VALUES ('30 blocked chat read denied','FAIL'); EXCEPTION WHEN raise_exception THEN INSERT INTO audit_results VALUES ('30 blocked chat read denied',CASE WHEN SQLERRM='Chat unavailable' THEN 'PASS' ELSE 'FAIL' END); END;
 BEGIN PERFORM public.send_music_wave(b); INSERT INTO audit_results VALUES ('31 blocked secret wave denied','FAIL'); EXCEPTION WHEN raise_exception THEN INSERT INTO audit_results VALUES ('31 blocked secret wave denied',CASE WHEN SQLERRM='Action unavailable' THEN 'PASS' ELSE 'FAIL' END); END;
END $$;
RESET ROLE;
SELECT test,result FROM audit_results ORDER BY test;
ROLLBACK;
