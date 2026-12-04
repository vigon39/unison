-- Read-only configuration smoke test. Does not replace behavioral RLS tests.
select c.relname as table_name, c.relrowsecurity as rls_enabled
from pg_class c join pg_namespace n on n.oid=c.relnamespace
where n.nspname='public' and c.relname in ('profiles','music_dna','favorite_artists')
order by c.relname;
select tablename, policyname, roles, cmd, qual, with_check
from pg_policies where schemaname='public' and tablename in ('profiles','music_dna','favorite_artists');
select has_function_privilege('anon','public.discover_people()','EXECUTE') as anon_can_execute,
has_function_privilege('authenticated','public.discover_people()','EXECUTE') as authenticated_can_execute;
select pg_get_functiondef('public.discover_people()'::regprocedure);
select pg_get_constraintdef(oid) from pg_constraint where conrelid='public.profiles'::regclass;
select column_default,is_nullable from information_schema.columns where table_schema='public' and table_name='profiles' and column_name='is_discoverable';
