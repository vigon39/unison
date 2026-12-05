-- UNISON Security Audit 03. LAB only; execute entire script together.
BEGIN;
CREATE TEMP TABLE audit_ids(k text PRIMARY KEY,id uuid NOT NULL) ON COMMIT DROP;
INSERT INTO audit_ids SELECT 'a',id FROM auth.users WHERE email='alex-lab@example.com';
INSERT INTO audit_ids SELECT 'b',id FROM auth.users WHERE email='mila-lab@example.com';
DO $$ BEGIN
 IF (SELECT count(*) FROM audit_ids)<>2 OR (SELECT count(*) FROM public.profiles WHERE id IN (SELECT id FROM audit_ids))<>2 THEN RAISE EXCEPTION 'Two LAB profiles required'; END IF;
END $$;
CREATE TEMP TABLE audit_results(test text,result text) ON COMMIT DROP;
GRANT SELECT ON audit_ids TO authenticated;
GRANT INSERT ON audit_results TO authenticated;
-- Prepare isolated transactional fixture.
DELETE FROM public.user_blocks WHERE user_id IN (SELECT id FROM audit_ids) AND blocked_user_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_friends WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_waves WHERE sender_id IN (SELECT id FROM audit_ids) AND receiver_id IN (SELECT id FROM audit_ids);
DELETE FROM public.music_rate_events WHERE actor_id IN (SELECT id FROM audit_ids);
UPDATE public.profiles SET is_discoverable=true WHERE id IN (SELECT id FROM audit_ids);
INSERT INTO public.music_friends(sender_id,receiver_id,status,accepted_at)
SELECT a.id,b.id,'accepted',now() FROM audit_ids a,audit_ids b WHERE a.k='a' AND b.k='b';
-- Helper runs with caller privileges, verifies exact rejection reason.
CREATE FUNCTION pg_temp.expect_error(stmt text,expected text) RETURNS text LANGUAGE plpgsql SECURITY INVOKER AS $$
BEGIN
 EXECUTE stmt;
 RETURN 'FAIL: accepted';
EXCEPTION WHEN OTHERS THEN
 RETURN CASE WHEN SQLERRM=expected THEN 'PASS' ELSE 'FAIL: '||SQLSTATE END;
END $$;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',(SELECT id::text FROM audit_ids WHERE k='a'),true);
DO $$
DECLARE b uuid:=(SELECT id FROM audit_ids WHERE k='b'); i integer; m uuid;
BEGIN
 INSERT INTO audit_results VALUES ('01 direct rate log read denied',CASE WHEN NOT has_table_privilege(current_user,'public.music_rate_events','SELECT') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('02 direct rate log delete denied',CASE WHEN NOT has_table_privilege(current_user,'public.music_rate_events','DELETE') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('03 private limiter cannot be called directly',CASE WHEN NOT has_function_privilege(current_user,'public.consume_music_rate(uuid,uuid,text)','EXECUTE') THEN 'PASS' ELSE 'FAIL' END);
 INSERT INTO audit_results VALUES ('04 empty message rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,''),'Invalid message'));
 INSERT INTO audit_results VALUES ('05 whitespace message rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,E'\t\n '),'Invalid message'));
 INSERT INTO audit_results VALUES ('06 oversized message rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,repeat('x',2001)),'Invalid message'));
 INSERT INTO audit_results VALUES ('07 fake deletion marker rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,'[UNISON_DELETED]'),'Invalid message'));
 INSERT INTO audit_results VALUES ('08 malformed music card rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,'UNISON_SHARE_V1:{bad'),'Invalid message'));
 INSERT INTO audit_results VALUES ('09 incomplete music card rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,'UNISON_SHARE_V1:{}'),'Invalid message'));
 m:=public.send_music_message(b,'UNISON audit ordinary message');
 INSERT INTO audit_results VALUES ('10 ordinary message accepted',CASE WHEN m IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);
 m:=public.send_music_message(b,'UNISON_SHARE_V1:{"type":"artist","id":"11111111-1111-4111-8111-111111111111","title":"Audit artist","artist":"","comment":""}');
 INSERT INTO audit_results VALUES ('11 structurally valid card accepted',CASE WHEN m IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);
 FOR i IN 1..28 LOOP PERFORM public.send_music_message(b,'UNISON audit rate fixture'); END LOOP;
 INSERT INTO audit_results VALUES ('12 message 31 within minute rejected',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,'UNISON audit limit'),'Music rate limit'));
END $$;
RESET ROLE;
-- Simulate elapsed time and the daily limit without waiting or flooding.
UPDATE public.music_rate_events SET created_at=clock_timestamp()-interval '2 minutes' WHERE actor_id=(SELECT id FROM audit_ids WHERE k='a') AND action='chat';
SET LOCAL ROLE authenticated;
DO $$ DECLARE b uuid:=(SELECT id FROM audit_ids WHERE k='b'); BEGIN
 INSERT INTO audit_results VALUES ('13 chat resumes after minute',CASE WHEN public.send_music_message(b,'UNISON audit resume') IS NOT NULL THEN 'PASS' ELSE 'FAIL' END);
END $$;
RESET ROLE;
DELETE FROM public.music_rate_events WHERE actor_id=(SELECT id FROM audit_ids WHERE k='a') AND action='chat';
INSERT INTO public.music_rate_events(actor_id,target_id,action,created_at)
SELECT a.id,b.id,'chat',clock_timestamp()-interval '2 hours' FROM audit_ids a,audit_ids b,generate_series(1,500) WHERE a.k='a' AND b.k='b';
SET LOCAL ROLE authenticated;
DO $$ DECLARE b uuid:=(SELECT id FROM audit_ids WHERE k='b'); BEGIN
 INSERT INTO audit_results VALUES ('14 daily chat limit enforced',pg_temp.expect_error(format('SELECT public.send_music_message(%L,%L)',b,'UNISON audit daily'),'Music rate limit'));
 PERFORM public.remove_music_friend(b);
 PERFORM public.send_friend_request(b);
 PERFORM public.send_friend_request(b);
 PERFORM public.cancel_friend_request(b);
 INSERT INTO audit_results VALUES ('15 cancelled invitation cooldown enforced',pg_temp.expect_error(format('SELECT public.send_friend_request(%L)',b),'Music rate limit'));
 PERFORM public.send_music_wave(b);
 PERFORM public.send_music_wave(b);
END $$;
RESET ROLE;
INSERT INTO audit_results SELECT '16 duplicate wave counted once',CASE WHEN count(*)=1 THEN 'PASS' ELSE 'FAIL' END FROM public.music_rate_events WHERE actor_id=(SELECT id FROM audit_ids WHERE k='a') AND action='wave';
INSERT INTO audit_results SELECT '17 duplicate invitation counted once',CASE WHEN count(*)=1 THEN 'PASS' ELSE 'FAIL' END FROM public.music_rate_events WHERE actor_id=(SELECT id FROM audit_ids WHERE k='a') AND action='friend';
DELETE FROM public.music_rate_events WHERE actor_id=(SELECT id FROM audit_ids WHERE k='a') AND action IN ('friend','wave');
INSERT INTO public.music_rate_events(actor_id,target_id,action,created_at)
SELECT a.id,b.id,'friend',clock_timestamp()-interval '2 hours' FROM audit_ids a,audit_ids b,generate_series(1,20) WHERE a.k='a' AND b.k='b';
INSERT INTO public.music_rate_events(actor_id,target_id,action,created_at)
SELECT a.id,b.id,'wave',clock_timestamp()-interval '2 hours' FROM audit_ids a,audit_ids b,generate_series(1,50) WHERE a.k='a' AND b.k='b';
SET LOCAL ROLE authenticated;
DO $$ DECLARE b uuid:=(SELECT id FROM audit_ids WHERE k='b'); BEGIN
 PERFORM public.cancel_music_wave(b);
 INSERT INTO audit_results VALUES ('18 daily wave limit enforced after cancel',pg_temp.expect_error(format('SELECT public.send_music_wave(%L)',b),'Music rate limit'));
 INSERT INTO audit_results VALUES ('19 daily friend limit enforced',pg_temp.expect_error(format('SELECT public.send_friend_request(%L)',b),'Music rate limit'));
END $$;
RESET ROLE;
UPDATE public.music_rate_events SET created_at=clock_timestamp()-interval '25 hours' WHERE actor_id=(SELECT id FROM audit_ids WHERE k='a');
SET LOCAL ROLE authenticated;
DO $$ DECLARE b uuid:=(SELECT id FROM audit_ids WHERE k='b'); BEGIN
 PERFORM public.send_friend_request(b);
 INSERT INTO audit_results VALUES ('20 friend cooldown expires',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_friends() WHERE user_id=b AND relationship='outgoing') THEN 'PASS' ELSE 'FAIL' END);
 PERFORM public.send_music_wave(b);
 INSERT INTO audit_results VALUES ('21 wave limit expires',CASE WHEN EXISTS(SELECT 1 FROM public.get_music_waves_v2() WHERE user_id=b) THEN 'PASS' ELSE 'FAIL' END);
END $$;
RESET ROLE;
SELECT test,result FROM audit_results ORDER BY test;
ROLLBACK;
