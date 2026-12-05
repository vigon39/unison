-- UNISON Security Audit 04 -- three-account privacy and report protection.
-- LAB ONLY. Execute entire script together. No permanent fixture changes.
BEGIN;
CREATE TEMP TABLE audit_ids(k text PRIMARY KEY,id uuid NOT NULL) ON COMMIT DROP;
INSERT INTO audit_ids SELECT 'a',id FROM auth.users WHERE email='alex-lab@example.com';
INSERT INTO audit_ids SELECT 'b',id FROM auth.users WHERE email='mila-lab@example.com';
INSERT INTO audit_ids SELECT 'c',id FROM auth.users WHERE email='nikola-lab@example.com';
DO $$ BEGIN
 IF (SELECT count(*) FROM audit_ids)<>3 OR (SELECT count(*) FROM public.profiles WHERE id IN (SELECT id FROM audit_ids))<>3 THEN RAISE EXCEPTION 'Three LAB profiles required'; END IF;
END $$;
CREATE TEMP TABLE audit_results(test text,result text) ON COMMIT DROP;
CREATE TEMP TABLE audit_fixture(k text PRIMARY KEY,id uuid NOT NULL) ON COMMIT DROP;
GRANT SELECT ON audit_ids,audit_fixture TO authenticated;
GRANT INSERT ON audit_results TO authenticated;
CREATE FUNCTION pg_temp.expect_state(stmt text,expected text,expected_message text DEFAULT NULL) RETURNS text LANGUAGE plpgsql SECURITY INVOKER AS $$
BEGIN
 EXECUTE stmt; RETURN 'FAIL: accepted';
EXCEPTION WHEN OTHERS THEN
 RETURN CASE WHEN SQLSTATE=expected AND (expected_message IS NULL OR SQLERRM=expected_message) THEN 'PASS' ELSE 'FAIL: '||SQLSTATE END;
END $$;
-- Isolate relationships between test accounts, restore on rollback.
DELETE FROM public.user_blocks WHERE user_id IN (SELECT id FROM audit_ids) AND blocked_user_id IN (SELECT id FROM audit_ids);
DELETE FROM public.hidden_profiles WHERE user_id IN (SELECT id FROM audit_ids) AND hidden_user_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_friends WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_greetings WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_waves WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
DELETE FROM public.user_reports WHERE reporter_id=(SELECT id FROM audit_ids WHERE k='c');
UPDATE public.profiles SET is_discoverable=true WHERE id IN (SELECT id FROM audit_ids);
UPDATE public.music_dna SET share_live_dna=false WHERE user_id IN (SELECT id FROM audit_ids);
INSERT INTO public.music_friends(sender_id,receiver_id,status,accepted_at)
SELECT a.id,b.id,'accepted',now() FROM audit_ids a,audit_ids b WHERE a.k='a' AND b.k='b';
WITH ins AS (
 INSERT INTO public.music_messages(sender_id,receiver_id,body)
 SELECT a.id,b.id,'UNISON AUDIT 04 PRIVATE FIXTURE' FROM audit_ids a,audit_ids b WHERE a.k='a' AND b.k='b' RETURNING id
) INSERT INTO audit_fixture SELECT 'message',id FROM ins;
WITH ins AS (
 INSERT INTO public.music_greetings(sender_id,receiver_id)
 SELECT a.id,b.id FROM audit_ids a,audit_ids b WHERE a.k='a' AND b.k='b' RETURNING id
) INSERT INTO audit_fixture SELECT 'greeting',id FROM ins;
INSERT INTO public.music_waves(sender_id,receiver_id)
SELECT a.id,b.id FROM audit_ids a,audit_ids b WHERE a.k='a' AND b.k='b';
-- Positive control: the intended recipient really can see the fixture.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE k='b'),true);
DO $$ DECLARE a uuid:=(SELECT id FROM audit_ids WHERE k='a'); m uuid:=(SELECT id FROM audit_fixture WHERE k='message'); BEGIN
 INSERT INTO audit_results VALUES ('01 intended recipient can read fixture',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_messages(a) WHERE message_id=m) THEN 'PASS' ELSE 'FAIL' END);
END $$;
-- Act as the independent third member.
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE k='c'),true);
DO $$
DECLARE a uuid:=(SELECT id FROM audit_ids WHERE k='a'); b uuid:=(SELECT id FROM audit_ids WHERE k='b'); m uuid:=(SELECT id FROM audit_fixture WHERE k='message'); g uuid:=(SELECT id FROM audit_fixture WHERE k='greeting'); n integer;
BEGIN
 INSERT INTO audit_results VALUES ('02 third party cannot see fixture via Alex',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_messages(a) WHERE message_id=m) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('03 third party cannot see fixture via Mila',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_messages(b) WHERE message_id=m) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('04 third party cannot edit message',pg_temp.expect_state(format('SELECT public.edit_music_message(%L,%L)',m,'audit edit'),'P0001','Action unavailable'));
 INSERT INTO audit_results VALUES ('05 third party cannot delete message',pg_temp.expect_state(format('SELECT public.delete_music_message(%L)',m),'P0001','Action unavailable'));
 INSERT INTO audit_results VALUES ('06 third party cannot hide message',pg_temp.expect_state(format('SELECT public.hide_music_message(%L)',m),'P0001','Action unavailable'));
 PERFORM public.mark_music_messages_read(a);
 INSERT INTO audit_results VALUES ('07 third party cannot see greeting',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_greetings() WHERE greeting_id=g) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('08 third party cannot mark greeting seen',CASE WHEN NOT public.mark_music_greeting_seen(g) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('09 third party cannot see private wave',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id IN (a,b)) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('10 third party cannot see private friendship',CASE WHEN NOT EXISTS(SELECT 1 FROM public.get_music_friends() WHERE user_id IN (a,b)) THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('11 foreign Live DNA private',CASE WHEN public.get_shared_live_dna(a) IS NULL THEN 'PASS' ELSE 'FAIL' END);
 UPDATE public.profiles SET bio='AUDIT' WHERE id=a; GET DIAGNOSTICS n=ROW_COUNT;
 INSERT INTO audit_results VALUES ('12 foreign profile update denied',CASE WHEN n=0 THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('13 public profile photo path allowed',CASE WHEN public.can_view_portrait(a::text||'/1.jpg') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('14 foreign photo ownership denied',CASE WHEN NOT public.owns_portrait(a::text||'/1.jpg') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('15 invalid photo path denied',CASE WHEN NOT public.can_view_portrait(a::text||'/6.jpg') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('16 own photo ownership allowed',CASE WHEN public.owns_portrait(auth.uid()::text||'/1.jpg') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO public.user_reports(reporter_id,reported_user_id,reason) VALUES(auth.uid(),a,'spam');
 INSERT INTO audit_results VALUES ('17 duplicate report denied',pg_temp.expect_state(format('INSERT INTO public.user_reports(reporter_id,reported_user_id,reason) VALUES(%L,%L,%L)',auth.uid(),a,'spam'),'23505'));
 INSERT INTO audit_results VALUES ('18 forged reporter denied',pg_temp.expect_state(format('INSERT INTO public.user_reports(reporter_id,reported_user_id,reason) VALUES(%L,%L,%L)',a,b,'spam'),'P0001','Action unavailable'));
 INSERT INTO audit_results VALUES ('19 report status cannot be supplied',pg_temp.expect_state(format('INSERT INTO public.user_reports(reporter_id,reported_user_id,reason,status) VALUES(%L,%L,%L,%L)',auth.uid(),b,'spam','resolved'),'42501'));
 INSERT INTO public.user_reports(reporter_id,reported_user_id,reason)
 SELECT auth.uid(),a,r FROM unnest(ARRAY['harassment','fraud','fake_profile','underage','inappropriate_content','other']) r;
 INSERT INTO public.user_reports(reporter_id,reported_user_id,reason)
 SELECT auth.uid(),b,r FROM unnest(ARRAY['spam','harassment','fraud']) r;
 INSERT INTO audit_results VALUES ('20 report 11 denied',pg_temp.expect_state(format('INSERT INTO public.user_reports(reporter_id,reported_user_id,reason) VALUES(%L,%L,%L)',auth.uid(),b,'other'),'P0001','Report rate limit'));
 INSERT INTO audit_results VALUES ('21 cleanup unavailable to members',CASE WHEN NOT has_function_privilege(current_user,'public.cleanup_music_rate_events()','EXECUTE') THEN 'PASS' ELSE 'FAIL' END);
END $$;
RESET ROLE;
INSERT INTO audit_results SELECT '22 third party cannot mark foreign message read',CASE WHEN read_at IS NULL THEN 'PASS' ELSE 'FAIL' END FROM public.music_messages WHERE id=(SELECT id FROM audit_fixture WHERE k='message');
INSERT INTO audit_results SELECT '23 foreign message remains unchanged',CASE WHEN body='UNISON AUDIT 04 PRIVATE FIXTURE' AND deleted_at IS NULL AND edited_at IS NULL AND NOT hidden_by_sender AND NOT hidden_by_receiver THEN 'PASS' ELSE 'FAIL' END FROM public.music_messages WHERE id=(SELECT id FROM audit_fixture WHERE k='message');
INSERT INTO audit_results SELECT '24 ten valid reports saved',CASE WHEN count(*)=10 THEN 'PASS' ELSE 'FAIL' END FROM public.user_reports WHERE reporter_id=(SELECT id FROM audit_ids WHERE k='c');
-- Actual storage metadata visibility, not binary download.
INSERT INTO audit_results VALUES ('25 Alex photo fixture exists',CASE WHEN EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-photos' AND split_part(name,'/',1)=(SELECT id::text FROM audit_ids WHERE k='a')) THEN 'PASS' ELSE 'SKIP: no photo' END);
UPDATE public.profiles SET is_discoverable=false WHERE id=(SELECT id FROM audit_ids WHERE k='a');
SET LOCAL ROLE authenticated;
DO $$ DECLARE a uuid:=(SELECT id FROM audit_ids WHERE k='a'); BEGIN
 INSERT INTO audit_results VALUES ('26 closed profile photo path denied',CASE WHEN NOT public.can_view_portrait(a::text||'/1.jpg') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('27 closed profile storage metadata hidden',CASE WHEN NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-photos' AND split_part(name,'/',1)=a::text) THEN 'PASS' ELSE 'FAIL' END);
END $$;
RESET ROLE;
UPDATE public.profiles SET is_discoverable=true WHERE id=(SELECT id FROM audit_ids WHERE k='a');
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE k='a'),true);
INSERT INTO public.user_blocks(user_id,blocked_user_id) SELECT auth.uid(),id FROM audit_ids WHERE k='c';
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE k='c'),true);
DO $$ DECLARE a uuid:=(SELECT id FROM audit_ids WHERE k='a'); BEGIN
 INSERT INTO audit_results VALUES ('28 reverse block photo path denied',CASE WHEN NOT public.can_view_portrait(a::text||'/1.jpg') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('29 reverse block storage metadata hidden',CASE WHEN NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='profile-photos' AND split_part(name,'/',1)=a::text) THEN 'PASS' ELSE 'FAIL' END);
END $$;
RESET ROLE;
SELECT test,result FROM audit_results ORDER BY test;
ROLLBACK;
