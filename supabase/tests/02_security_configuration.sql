-- UNISON Security & Stability: read-only configuration audit.
-- No user records, credentials or message contents are returned.
WITH expected(name, access) AS (
 VALUES ('profiles','own'),('music_dna','own'),('favorite_artists','own'),
 ('hidden_profiles','own'),('user_blocks','own'),('user_reports','report'),
 ('music_waves','rpc'),('music_friends','rpc'),('music_messages','rpc'),('music_greetings','rpc')
), tab AS (
 SELECT e.*,c.oid,c.relrowsecurity FROM expected e
 LEFT JOIN pg_namespace n ON n.nspname='public'
 LEFT JOIN pg_class c ON c.relnamespace=n.oid AND c.relname=e.name AND c.relkind IN ('r','p')
), checks AS (
 SELECT '01 table exists: '||name AS test, oid IS NOT NULL AS ok FROM tab
 UNION ALL SELECT '02 RLS enabled: '||name,coalesce(relrowsecurity,false) FROM tab
 UNION ALL SELECT '03 anon no table access: '||name,coalesce(NOT (has_table_privilege('anon',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER')),false) FROM tab
 UNION ALL SELECT '04 authenticated RPC-only: '||name,coalesce(NOT has_table_privilege('authenticated',oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER'),false) FROM tab WHERE access='rpc'
 UNION ALL SELECT '05 reports not readable or editable',coalesce(NOT has_table_privilege('authenticated',oid,'SELECT,UPDATE,DELETE,TRUNCATE'),false) FROM tab WHERE access='report'
 UNION ALL SELECT '06 private photo bucket', EXISTS(SELECT 1 FROM storage.buckets WHERE id='profile-photos' AND public=false)
 UNION ALL SELECT '07 storage RLS', EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='storage' AND c.relname='objects' AND c.relrowsecurity)
 UNION ALL SELECT '08 discoverability defaults off', EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='profiles' AND column_name='is_discoverable' AND column_default='false' AND is_nullable='NO')
 UNION ALL SELECT '09 Live DNA sharing defaults off', EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='public' AND table_name='music_dna' AND column_name='share_live_dna' AND column_default='false' AND is_nullable='NO')
 UNION ALL SELECT '10 anon cannot execute: '||p.oid::regprocedure::text, NOT has_function_privilege('anon',p.oid,'EXECUTE') FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.prosecdef
 UNION ALL SELECT '11 definer fixed empty search path: '||p.oid::regprocedure::text,coalesce(p.proconfig @> ARRAY['search_path=""'],false) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='public' AND p.prosecdef
)
SELECT test,CASE WHEN ok THEN 'PASS' ELSE 'REVIEW' END AS result FROM checks ORDER BY test;
