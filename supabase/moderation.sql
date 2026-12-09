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
