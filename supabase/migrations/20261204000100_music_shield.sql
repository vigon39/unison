-- Music Shield: equivalent reconstruction of migration applied to LAB 2026-12-04.
-- Apply only after initial and discovery migrations, once.
begin;
create table public.hidden_profiles (
 user_id uuid not null references public.profiles(id) on delete cascade,
 hidden_user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key (user_id, hidden_user_id), check (user_id <> hidden_user_id)
);
create table public.user_blocks (
 user_id uuid not null references public.profiles(id) on delete cascade,
 blocked_user_id uuid not null references public.profiles(id) on delete cascade,
 created_at timestamptz not null default now(),
 primary key (user_id, blocked_user_id), check (user_id <> blocked_user_id)
);
create index user_blocks_target_idx on public.user_blocks(blocked_user_id);
create table public.user_reports (
 id uuid primary key default gen_random_uuid(),
 reporter_id uuid not null references public.profiles(id) on delete cascade,
 reported_user_id uuid not null references public.profiles(id) on delete cascade,
 reason text not null check (reason in ('harassment','spam','fraud','fake_profile','underage','inappropriate_content','other')),
 details text check (char_length(details)<=2000),
 status text not null default 'pending' check (status in ('pending','reviewed','resolved','dismissed')),
 created_at timestamptz not null default now(),
 check (reporter_id <> reported_user_id), unique(reporter_id,reported_user_id,reason)
);
alter table public.hidden_profiles enable row level security;
alter table public.user_blocks enable row level security;
alter table public.user_reports enable row level security;
revoke all on public.hidden_profiles, public.user_blocks, public.user_reports from public, anon, authenticated;
grant select, delete on public.hidden_profiles, public.user_blocks to authenticated;
grant insert(user_id,hidden_user_id) on public.hidden_profiles to authenticated;
grant insert(user_id,blocked_user_id) on public.user_blocks to authenticated;
grant insert(reporter_id,reported_user_id,reason,details) on public.user_reports to authenticated;
create policy "Read own hidden profiles" on public.hidden_profiles for select to authenticated using ((select auth.uid())=user_id);
create policy "Insert own hidden profiles" on public.hidden_profiles for insert to authenticated with check ((select auth.uid())=user_id);
create policy "Delete own hidden profiles" on public.hidden_profiles for delete to authenticated using ((select auth.uid())=user_id);
create policy "Read own blocks" on public.user_blocks for select to authenticated using ((select auth.uid())=user_id);
create policy "Insert own blocks" on public.user_blocks for insert to authenticated with check ((select auth.uid())=user_id);
create policy "Delete own blocks" on public.user_blocks for delete to authenticated using ((select auth.uid())=user_id);
create policy "Submit own reports" on public.user_reports for insert to authenticated with check ((select auth.uid())=reporter_id);
create or replace function public.discover_people()
returns table (user_id uuid, display_name text, age integer, country text, city text, bio text, language text, favorite_song text, favorite_album text, favorite_era text, favorite_genres text[], listening_habits text[], connection_goal text, artists text[])
language sql stable security definer set search_path = ''
as $$
 select p.id, p.display_name, extract(year from age(p.birth_date))::integer,
 p.country, p.city, p.bio, p.language, m.favorite_song, m.favorite_album,
 m.favorite_era, m.favorite_genres, m.listening_habits, m.connection_goal,
 array(select f.artist_name from public.favorite_artists f where f.user_id = p.id order by f.artist_name)
 from public.profiles p join public.music_dna m on m.user_id = p.id
 where p.is_discoverable = true and auth.uid() is not null and p.id <> auth.uid()
 and not exists (select 1 from public.hidden_profiles h where h.user_id=auth.uid() and h.hidden_user_id=p.id)
 and not exists (select 1 from public.user_blocks b where (b.user_id=auth.uid() and b.blocked_user_id=p.id) or (b.user_id=p.id and b.blocked_user_id=auth.uid()))
 order by p.id limit 100;
$$;
revoke all on function public.discover_people() from public, anon, authenticated;
grant execute on function public.discover_people() to authenticated;
commit;
