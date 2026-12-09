-- =====================================================================
-- Postmark: ALL database setup in one go.
-- Safe to run more than once. Paste this whole file into
-- Supabase -> SQL Editor -> New query, then press Run.
-- (It's the six files in this folder joined together, in the right order.)
-- =====================================================================

-- ===================== schema.sql =====================
-- Postmark: one saved passport per signed-in traveller.
-- Run this once in the Supabase SQL Editor.

create table if not exists public.passports (
  user_id  uuid primary key references auth.users (id) on delete cascade,
  state    jsonb not null,
  saved_at text  not null,
  dev      text
);

alter table public.passports enable row level security;

-- Each traveller can read and write only their own passport.
drop policy if exists "read own passport" on public.passports;
create policy "read own passport"   on public.passports for select using (auth.uid() = user_id);
drop policy if exists "insert own passport" on public.passports;
create policy "insert own passport" on public.passports for insert with check (auth.uid() = user_id);
drop policy if exists "update own passport" on public.passports;
create policy "update own passport" on public.passports for update using (auth.uid() = user_id) with check (auth.uid() = user_id);
drop policy if exists "delete own passport" on public.passports;
create policy "delete own passport" on public.passports for delete using (auth.uid() = user_id);

-- ===================== friends.sql =====================
-- Postmark friends: public cards, friend codes and private postcards.
-- Run this once in the Supabase SQL Editor (after schema.sql).

-- 1. Each traveller's card: what friends see.
create table if not exists public.profiles (
  user_id    uuid primary key references auth.users (id) on delete cascade,
  code       text not null,
  given      text,
  home       text,
  av         jsonb,
  cities     jsonb,
  updated_at timestamptz default now()
);
create index if not exists profiles_code_idx on public.profiles (code);
alter table public.profiles enable row level security;

-- You can read and write only your own card directly.
drop policy if exists "read own profile" on public.profiles;
create policy "read own profile"   on public.profiles for select using (auth.uid() = user_id);
drop policy if exists "insert own profile" on public.profiles;
create policy "insert own profile" on public.profiles for insert with check (auth.uid() = user_id);
drop policy if exists "update own profile" on public.profiles;
create policy "update own profile" on public.profiles for update using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- Other people's cards are reached only through these two functions:
-- by friend code, or by ids you already hold (your friends).
create or replace function public.profile_by_code(p_code text)
returns table (user_id uuid, code text, given text, home text, av jsonb, cities jsonb)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.code, p.given, p.home, p.av, p.cities
  from public.profiles p where p.code = upper(p_code) limit 1
$$;

create or replace function public.profiles_by_ids(p_ids uuid[])
returns table (user_id uuid, code text, given text, home text, av jsonb, cities jsonb)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.code, p.given, p.home, p.av, p.cities
  from public.profiles p where p.user_id = any (p_ids) limit 200
$$;

revoke all on function public.profile_by_code(text) from public, anon;
revoke all on function public.profiles_by_ids(uuid[]) from public, anon;
grant execute on function public.profile_by_code(text) to authenticated;
grant execute on function public.profiles_by_ids(uuid[]) to authenticated;

-- 2. Postcards between travellers. Only the recipient can read or remove one.
create table if not exists public.postcards (
  id         bigint generated always as identity primary key,
  to_user    uuid not null references auth.users (id) on delete cascade,
  from_user  uuid not null references auth.users (id) on delete cascade,
  city       text not null,
  msg        text check (char_length(msg) <= 140),
  sent_on    text,
  env        text,
  created_at timestamptz default now()
);
create index if not exists postcards_to_idx on public.postcards (to_user);
alter table public.postcards enable row level security;

drop policy if exists "send a postcard as yourself" on public.postcards;
create policy "send a postcard as yourself" on public.postcards for insert with check (auth.uid() = from_user);
drop policy if exists "read postcards sent to you" on public.postcards;
create policy "read postcards sent to you"  on public.postcards for select using (auth.uid() = to_user);
drop policy if exists "clear postcards sent to you" on public.postcards;
create policy "clear postcards sent to you" on public.postcards for delete using (auth.uid() = to_user);

-- ===================== together.sql =====================
-- Postmark: mutual friends and trips planned together.
-- Run this once in the Supabase SQL Editor (after schema.sql and friends.sql).

-- 1. Adding someone's code tells them, and they add you back automatically.
create table if not exists public.friend_links (
  id         bigint generated always as identity primary key,
  from_user  uuid not null references auth.users (id) on delete cascade,
  to_user    uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz default now(),
  unique (from_user, to_user)
);
alter table public.friend_links enable row level security;
drop policy if exists "add a friend as yourself" on public.friend_links;
create policy "add a friend as yourself" on public.friend_links for insert with check (auth.uid() = from_user);
drop policy if exists "see your friend links" on public.friend_links;
create policy "see your friend links"    on public.friend_links for select using (auth.uid() = to_user or auth.uid() = from_user);
drop policy if exists "clear links sent to you" on public.friend_links;
create policy "clear links sent to you"  on public.friend_links for delete using (auth.uid() = to_user);

-- 2. Shared trips and who is on them.
create table if not exists public.shared_trips (
  id         uuid primary key,
  owner      uuid not null references auth.users (id) on delete cascade,
  data       jsonb not null,
  updated_at timestamptz default now(),
  updated_by uuid
);
create table if not exists public.trip_members (
  trip_id    uuid not null references public.shared_trips (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  status     text not null default 'invited' check (status in ('invited', 'joined')),
  invited_by uuid,
  created_at timestamptz default now(),
  primary key (trip_id, user_id)
);
create index if not exists trip_members_user_idx on public.trip_members (user_id);
alter table public.shared_trips enable row level security;
alter table public.trip_members enable row level security;

-- Your relationship to a trip: 'owner', 'joined', 'invited' or nothing.
create or replace function public.trip_status(t uuid)
returns text language sql stable security definer set search_path = public as $$
  select case
    when exists (select 1 from shared_trips s where s.id = t and s.owner = auth.uid()) then 'owner'
    else (select m.status from trip_members m where m.trip_id = t and m.user_id = auth.uid())
  end
$$;
revoke all on function public.trip_status(uuid) from public, anon;
grant execute on function public.trip_status(uuid) to authenticated;

drop policy if exists "create your own trip" on public.shared_trips;
create policy "create your own trip"         on public.shared_trips for insert with check (auth.uid() = owner);
drop policy if exists "people on the trip can see it" on public.shared_trips;
create policy "people on the trip can see it" on public.shared_trips for select using (auth.uid() = owner or public.trip_status(id) is not null);
drop policy if exists "people on the trip can edit" on public.shared_trips;
create policy "people on the trip can edit"   on public.shared_trips for update using (public.trip_status(id) in ('owner', 'joined')) with check (public.trip_status(id) in ('owner', 'joined'));
drop policy if exists "the planner can delete it" on public.shared_trips;
create policy "the planner can delete it"     on public.shared_trips for delete using (auth.uid() = owner);

drop policy if exists "see who is on your trips" on public.trip_members;
create policy "see who is on your trips" on public.trip_members for select using (user_id = auth.uid() or public.trip_status(trip_id) in ('owner', 'joined'));
drop policy if exists "invite people to a trip" on public.trip_members;
create policy "invite people to a trip"  on public.trip_members for insert with check (public.trip_status(trip_id) in ('owner', 'joined') and (status = 'invited' or user_id = auth.uid()));
drop policy if exists "accept your own invite" on public.trip_members;
create policy "accept your own invite"   on public.trip_members for update using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "decline, leave or remove" on public.trip_members;
create policy "decline, leave or remove" on public.trip_members for delete using (user_id = auth.uid() or public.trip_status(trip_id) = 'owner');

-- Only these columns can ever be changed after a row is created.
revoke update on public.shared_trips from authenticated, anon;
grant update (data, updated_at, updated_by) on public.shared_trips to authenticated;
revoke update on public.trip_members from authenticated, anon;
grant update (status) on public.trip_members to authenticated;

-- ===================== photos.sql =====================
-- Postmark: back up travel photos to your account.
-- Run this once in the Supabase SQL Editor (after schema.sql).
-- Photos are kept in a private bucket, one folder per traveller (named after their user id).
-- Only the owner can read, add, change or delete the files in their own folder.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('photos', 'photos', false, 5242880, array['image/jpeg'])
on conflict (id) do nothing;

drop policy if exists "photos: read own" on storage.objects;
create policy "photos: read own" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "photos: add own" on storage.objects;
create policy "photos: add own" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "photos: change own" on storage.objects;
create policy "photos: change own" on storage.objects for update to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "photos: delete own" on storage.objects;
create policy "photos: delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[1] = auth.uid()::text);

-- ---------------------------------------------------------------------------
-- Part 2 (run after together.sql): share photos with friends on trips you plan together,
-- and put your own photo on the front of a postcard.

-- Which of your photos you share with a trip. The app adds and removes rows for you:
-- photos taken in the trip's cities during its dates, unless you mark a photo private.
create table if not exists public.trip_photos (
  trip_id    uuid not null references public.shared_trips (id) on delete cascade,
  user_id    uuid not null references auth.users (id) on delete cascade,
  photo_id   text not null check (photo_id ~ '^[a-z0-9]{6,32}$'),
  city       text not null,
  taken      text,
  created_at timestamptz default now(),
  primary key (trip_id, user_id, photo_id)
);
alter table public.trip_photos enable row level security;

drop policy if exists "people on the trip see its photos" on public.trip_photos;
create policy "people on the trip see its photos" on public.trip_photos for select
  using (public.trip_status(trip_id) in ('owner', 'joined'));
drop policy if exists "share your own photos with your trips" on public.trip_photos;
create policy "share your own photos with your trips" on public.trip_photos for insert
  with check (user_id = auth.uid() and public.trip_status(trip_id) in ('owner', 'joined'));
drop policy if exists "unshare your own photos" on public.trip_photos;
create policy "unshare your own photos" on public.trip_photos for delete using (user_id = auth.uid());

-- Can the person asking open this photo file because it is shared with a trip they are on?
create or replace function public.trip_photo_visible(object_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from trip_photos tp
    where tp.user_id::text = split_part(object_name, '/', 1)
      and object_name in (tp.user_id::text || '/' || tp.photo_id || '.jpg', tp.user_id::text || '/' || tp.photo_id || '_t.jpg')
      and public.trip_status(tp.trip_id) in ('owner', 'joined')
  )
$$;
revoke all on function public.trip_photo_visible(text) from public, anon;
grant execute on function public.trip_photo_visible(text) to authenticated;

drop policy if exists "photos: friends on the trip" on storage.objects;
create policy "photos: friends on the trip" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and public.trip_photo_visible(name));

-- Postcard photos: the sender uploads a copy to <sender>/pc/<recipient>/<photo>.jpg, which only the recipient can open.
alter table public.postcards add column if not exists photo text;
drop policy if exists "photos: postcards sent to you" on storage.objects;
create policy "photos: postcards sent to you" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and (storage.foldername(name))[2] = 'pc' and (storage.foldername(name))[3] = auth.uid()::text);

-- ---------------------------------------------------------------------------
-- Part 3 (run after together.sql): friends see each other's stamp photos.
-- Each traveller's card lists the stamp photo of every city they've stamped (private photos are left out).
alter table public.profiles add column if not exists covers jsonb;

-- Two people are friends when either has added the other.
create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from friend_links where (from_user = a and to_user = b) or (from_user = b and to_user = a))
$$;
revoke all on function public.are_friends(uuid, uuid) from public, anon;
grant execute on function public.are_friends(uuid, uuid) to authenticated;

-- Stamp photo lists, only for people you're friends with.
create or replace function public.friend_covers(p_ids uuid[])
returns table (user_id uuid, covers jsonb)
language sql stable security definer set search_path = public as $$
  select p.user_id, p.covers from profiles p
  where p.user_id = any (p_ids) and p.covers is not null and public.are_friends(auth.uid(), p.user_id)
  limit 200
$$;
revoke all on function public.friend_covers(uuid[]) from public, anon;
grant execute on function public.friend_covers(uuid[]) to authenticated;

-- A friend can open a photo file only while it is one of your listed stamp photos.
create or replace function public.friend_cover_visible(object_name text)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from profiles p, jsonb_each_text(coalesce(p.covers, '{}'::jsonb)) c
    where p.user_id::text = split_part(object_name, '/', 1)
      and object_name in (p.user_id::text || '/' || c.value || '.jpg', p.user_id::text || '/' || c.value || '_t.jpg')
      and public.are_friends(auth.uid(), p.user_id)
  )
$$;
revoke all on function public.friend_cover_visible(text) from public, anon;
grant execute on function public.friend_cover_visible(text) to authenticated;

drop policy if exists "photos: friends' stamp photos" on storage.objects;
create policy "photos: friends' stamp photos" on storage.objects for select to authenticated
  using (bucket_id = 'photos' and public.friend_cover_visible(name));

-- ===================== account.sql =====================
-- Postmark: let travellers delete their own account from inside the app (required by the App Store).
-- Run this once in the Supabase SQL Editor. The app removes the person's photo files first,
-- then calls this function, which deletes everything else and finally the sign-in itself.
create or replace function public.delete_my_account()
returns void language plpgsql security definer set search_path = public, auth as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not signed in'; end if;
  if to_regclass('public.trip_photos')  is not null then execute 'delete from public.trip_photos where user_id = $1' using me; end if;
  if to_regclass('public.trip_members') is not null then execute 'delete from public.trip_members where user_id = $1' using me; end if;
  if to_regclass('public.shared_trips') is not null then execute 'delete from public.shared_trips where owner = $1' using me; end if;
  if to_regclass('public.friend_links') is not null then execute 'delete from public.friend_links where from_user = $1 or to_user = $1' using me; end if;
  if to_regclass('public.postcards')    is not null then execute 'delete from public.postcards where from_user = $1 or to_user = $1' using me; end if;
  if to_regclass('public.profiles')     is not null then execute 'delete from public.profiles where user_id = $1' using me; end if;
  if to_regclass('public.passports')    is not null then execute 'delete from public.passports where user_id = $1' using me; end if;
  delete from auth.users where id = me;
end
$$;
revoke all on function public.delete_my_account() from public, anon;
grant execute on function public.delete_my_account() to authenticated;

-- ===================== moderation.sql =====================
-- Postmark: community safety (needed for Google Play's user-generated content rules).
-- Run this once in the Supabase SQL Editor, after together.sql and photos.sql.
--  * blocks:   blocking someone stops their postcards, friend requests and photo sharing, both ways
--  * friends:  each traveller's own friend list, so "are these two friends?" stays true after the
--              one-off friend_links request has been picked up, and false as soon as either removes the other
--  * reports:  reports of people or photos, for you to review in the Supabase dashboard (Table Editor → reports)

-- ---------- blocks
create table if not exists public.blocks (
  blocker    uuid not null references auth.users (id) on delete cascade,
  blocked    uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz default now(),
  primary key (blocker, blocked)
);
alter table public.blocks enable row level security;
drop policy if exists "see your blocks" on public.blocks;
create policy "see your blocks"    on public.blocks for select using (auth.uid() = blocker);
drop policy if exists "block as yourself" on public.blocks;
create policy "block as yourself"  on public.blocks for insert with check (auth.uid() = blocker);
drop policy if exists "unblock as yourself" on public.blocks;
create policy "unblock as yourself" on public.blocks for delete using (auth.uid() = blocker);

create or replace function public.is_blocked(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from blocks where (blocker = a and blocked = b) or (blocker = b and blocked = a))
$$;
revoke all on function public.is_blocked(uuid, uuid) from public, anon;
grant execute on function public.is_blocked(uuid, uuid) to authenticated;

-- ---------- each traveller's own friend list
create table if not exists public.friends (
  owner      uuid not null references auth.users (id) on delete cascade,
  friend     uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz default now(),
  primary key (owner, friend)
);
alter table public.friends enable row level security;
drop policy if exists "see your friend list" on public.friends;
create policy "see your friend list"    on public.friends for select using (auth.uid() = owner);
drop policy if exists "add to your friend list" on public.friends;
create policy "add to your friend list" on public.friends for insert with check (auth.uid() = owner and not public.is_blocked(owner, friend));
drop policy if exists "remove from your friend list" on public.friends;
create policy "remove from your friend list" on public.friends for delete using (auth.uid() = owner);

-- Two people are friends while both have each other on their lists and neither has blocked the other.
-- (Replaces the version in photos.sql, so friends' stamp photos follow these rules too.)
create or replace function public.are_friends(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from friends where owner = a and friend = b)
     and exists (select 1 from friends where owner = b and friend = a)
     and not public.is_blocked(a, b)
$$;
revoke all on function public.are_friends(uuid, uuid) from public, anon;
grant execute on function public.are_friends(uuid, uuid) to authenticated;

-- ---------- blocked people can't send postcards or friend requests
drop policy if exists "send a postcard as yourself" on public.postcards;
create policy "send a postcard as yourself" on public.postcards for insert
  with check (auth.uid() = from_user and not public.is_blocked(from_user, to_user));
drop policy if exists "add a friend as yourself" on public.friend_links;
create policy "add a friend as yourself" on public.friend_links for insert
  with check (auth.uid() = from_user and not public.is_blocked(from_user, to_user));

-- Block someone: record it, end the friendship both ways and clear anything waiting from them.
create or replace function public.block_user(target uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or target is null or me = target then return; end if;
  insert into blocks (blocker, blocked) values (me, target) on conflict do nothing;
  delete from friends where (owner = me and friend = target) or (owner = target and friend = me);
  delete from friend_links where (from_user = me and to_user = target) or (from_user = target and to_user = me);
  delete from postcards where from_user = target and to_user = me;
end
$$;
revoke all on function public.block_user(uuid) from public, anon;
grant execute on function public.block_user(uuid) to authenticated;

-- ---------- reports
create table if not exists public.reports (
  id         bigint generated always as identity primary key,
  reporter   uuid not null default auth.uid() references auth.users (id) on delete cascade,
  reported   uuid references auth.users (id) on delete set null,
  kind       text not null check (kind in ('person', 'photo')),
  ref        text check (char_length(ref) <= 200),
  reason     text not null check (reason in ('name', 'photo', 'spam', 'stranger', 'bullying', 'other')),
  created_at timestamptz default now()
);
alter table public.reports enable row level security;
drop policy if exists "report as yourself" on public.reports;
create policy "report as yourself" on public.reports for insert with check (auth.uid() = reporter);
-- No select policy: only you, in the dashboard, can read reports.

-- Account deletion also clears these (account.sql deletes the sign-in, which cascades here).
