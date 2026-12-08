-- 1) الصداقة تشترط متابعة متبادلة  2) إبلاغ عن مستخدم  3) حظر  4) النشاط المشترك
-- شغّله مرة واحدة في SQL Editor.

-- ───── الصداقة تشترط متابعة متبادلة ─────
create or replace function public.is_mutual_follow(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.follows where follower_id = a and following_id = b)
     and exists (select 1 from public.follows where follower_id = b and following_id = a);
$$;
grant execute on function public.is_mutual_follow(uuid, uuid) to authenticated;

-- ───── الحظر ─────
create table if not exists public.blocks (
  blocker_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);
alter table public.blocks enable row level security;
drop policy if exists "blocks read own" on public.blocks;
create policy "blocks read own" on public.blocks
  for select to authenticated using (blocker_id = auth.uid());
grant select on public.blocks to authenticated;

-- محظور في أي اتجاه بين الاثنين
create or replace function public.is_blocked_pair(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.blocks
    where (blocker_id = a and blocked_id = b) or (blocker_id = b and blocked_id = a)
  );
$$;
grant execute on function public.is_blocked_pair(uuid, uuid) to authenticated;

create or replace function public.block_user(p_target uuid)
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or p_target is null or p_target = me then
    raise exception 'invalid_request';
  end if;
  insert into public.blocks (blocker_id, blocked_id) values (me, p_target)
  on conflict do nothing;
  delete from public.follows
   where (follower_id = me and following_id = p_target)
      or (follower_id = p_target and following_id = me);
  delete from public.friendships
   where (requester_id = me and addressee_id = p_target)
      or (requester_id = p_target and addressee_id = me);
  delete from public.notifications
   where (user_id = me and actor_id = p_target)
      or (user_id = p_target and actor_id = me);
end;
$$;

create or replace function public.unblock_user(p_target uuid)
returns void language sql security definer set search_path = public as $$
  delete from public.blocks where blocker_id = auth.uid() and blocked_id = p_target;
$$;
grant execute on function public.block_user(uuid) to authenticated;
grant execute on function public.unblock_user(uuid) to authenticated;

-- سياسات مقيِّدة: تُضاف فوق السياسات الحالية فلا تغيّرها.
-- المحظور (في أي اتجاه) لا تظهر منشوراته وتعليقاته ورسائله، ولا يتابع ولا يراسل.
drop policy if exists "posts hide blocked" on public.posts;
create policy "posts hide blocked" on public.posts
  as restrictive for select to authenticated
  using (not public.is_blocked_pair(auth.uid(), author_id));

drop policy if exists "comments hide blocked" on public.comments;
create policy "comments hide blocked" on public.comments
  as restrictive for select to authenticated
  using (not public.is_blocked_pair(auth.uid(), author_id));

drop policy if exists "messages hide blocked" on public.messages;
create policy "messages hide blocked" on public.messages
  as restrictive for select to authenticated
  using (not public.is_blocked_pair(sender_id, receiver_id));

drop policy if exists "messages no send blocked" on public.messages;
create policy "messages no send blocked" on public.messages
  as restrictive for insert to authenticated
  with check (not public.is_blocked_pair(sender_id, receiver_id));

drop policy if exists "follows no follow blocked" on public.follows;
create policy "follows no follow blocked" on public.follows
  as restrictive for insert to authenticated
  with check (not public.is_blocked_pair(follower_id, following_id));

-- ───── طلب الصداقة: متابعة متبادلة + غير محظور ─────
create or replace function public.friend_request(p_target uuid)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or p_target is null or p_target = me then
    raise exception 'invalid_request';
  end if;
  if not exists (select 1 from public.profiles where id = p_target) then
    raise exception 'user_not_found';
  end if;
  if public.is_friend(me, p_target) then return 'friends'; end if;
  if public.is_blocked_pair(me, p_target) then
    raise exception 'blocked';
  end if;
  if not public.is_mutual_follow(me, p_target) then
    raise exception 'mutual_follow_required';
  end if;

  -- هو أرسل لي طلباً سابقاً: نقبله مباشرة
  if exists (select 1 from public.friendships
             where requester_id = p_target and addressee_id = me and status = 'pending') then
    update public.friendships set status = 'accepted'
     where requester_id = p_target and addressee_id = me;
    insert into public.notifications (user_id, actor_id, type, body)
    values (p_target, me, 'friend_accept', '');
    return 'friends';
  end if;

  insert into public.friendships (requester_id, addressee_id, status)
  values (me, p_target, 'pending')
  on conflict do nothing;

  if not exists (select 1 from public.notifications
                 where user_id = p_target and actor_id = me and type = 'friend_request'
                   and created_at > now() - interval '1 day') then
    insert into public.notifications (user_id, actor_id, type, body)
    values (p_target, me, 'friend_request', '');
  end if;
  return 'pending_out';
end;
$$;
grant execute on function public.friend_request(uuid) to authenticated;

-- ───── الإبلاغ عن مستخدم ─────
create table if not exists public.user_reports (
  id uuid primary key default gen_random_uuid(),
  reported_id uuid not null references public.profiles(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reason text not null,
  created_at timestamptz not null default now(),
  unique (reported_id, reporter_id)
);
alter table public.user_reports enable row level security;
drop policy if exists "user_reports insert own" on public.user_reports;
create policy "user_reports insert own" on public.user_reports
  for insert to authenticated with check (reporter_id = auth.uid() and reported_id <> auth.uid());
drop policy if exists "user_reports read own" on public.user_reports;
create policy "user_reports read own" on public.user_reports
  for select to authenticated using (reporter_id = auth.uid());
grant select, insert on public.user_reports to authenticated;

-- ───── النشاط المشترك بيني وبين مستخدم ─────
create or replace function public.shared_activity(p_other uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null or p_other is null or p_other = me then return null; end if;
  return jsonb_build_object(
    'mutual_friends', (
      select count(*) from (
        select case when requester_id = me then addressee_id else requester_id end u
          from public.friendships
         where status = 'accepted' and (requester_id = me or addressee_id = me)
      ) a join (
        select case when requester_id = p_other then addressee_id else requester_id end u
          from public.friendships
         where status = 'accepted' and (requester_id = p_other or addressee_id = p_other)
      ) b using (u)
    ),
    'my_likes', (select count(*) from public.likes l join public.posts p on p.id = l.post_id
                  where l.user_id = me and p.author_id = p_other),
    'their_likes', (select count(*) from public.likes l join public.posts p on p.id = l.post_id
                     where l.user_id = p_other and p.author_id = me),
    'my_comments', (select count(*) from public.comments c join public.posts p on p.id = c.post_id
                     where c.author_id = me and p.author_id = p_other),
    'their_comments', (select count(*) from public.comments c join public.posts p on p.id = c.post_id
                        where c.author_id = p_other and p.author_id = me)
  );
end;
$$;
grant execute on function public.shared_activity(uuid) to authenticated;
