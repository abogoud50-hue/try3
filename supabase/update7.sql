-- ===== MARAM: الخصوصية + طلبات الصداقة + حجم الصور + المعجبين =====
-- نفّذه في Supabase ← SQL Editor، ثم ارفع النسخة الجديدة مباشرة.
-- آمن للتشغيل أكثر من مرة.

-- 1) إعدادات الخصوصية
alter table public.profiles add column if not exists is_private boolean not null default false;
alter table public.profiles add column if not exists avatar_visibility text not null default 'public';
alter table public.profiles add column if not exists cover_visibility text not null default 'public';
alter table public.profiles drop constraint if exists profiles_avatar_vis_check;
alter table public.profiles add constraint profiles_avatar_vis_check
  check (avatar_visibility in ('public','friends'));
alter table public.profiles drop constraint if exists profiles_cover_vis_check;
alter table public.profiles add constraint profiles_cover_vis_check
  check (cover_visibility in ('public','friends'));

-- 2) حجم/نسبة عرض صورة المنشور
alter table public.posts add column if not exists image_ratio text not null default 'auto';
alter table public.posts drop constraint if exists posts_image_ratio_check;
alter table public.posts add constraint posts_image_ratio_check
  check (image_ratio in ('auto','square','wide','tall'));

-- 3) طلبات الصداقة
create table if not exists public.friendships (
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz not null default now(),
  primary key (requester_id, addressee_id),
  check (requester_id <> addressee_id)
);
create index if not exists friendships_addressee_idx on public.friendships(addressee_id, status);

-- تحويل المتابعة المتبادلة الحالية إلى صداقة
insert into public.friendships (requester_id, addressee_id, status)
select f1.follower_id, f1.following_id, 'accepted'
from public.follows f1
join public.follows f2
  on f2.follower_id = f1.following_id and f2.following_id = f1.follower_id
where f1.follower_id < f1.following_id
on conflict do nothing;

alter table public.friendships enable row level security;
drop policy if exists "friendships read own" on public.friendships;
create policy "friendships read own" on public.friendships for select to authenticated
  using (requester_id = auth.uid() or addressee_id = auth.uid());
grant select on public.friendships to authenticated;

-- 4) الصداقة تعني قبول طلب
create or replace function public.is_friend(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.friendships f
    where f.status = 'accepted'
      and ((f.requester_id = a and f.addressee_id = b)
        or (f.requester_id = b and f.addressee_id = a))
  );
$$;

-- 5) صور الملف والغلاف في جداول مستقلة (لتطبيق الخصوصية عليها)
create table if not exists public.profile_avatars (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  url text not null
);
create table if not exists public.profile_covers (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  url text not null
);

insert into public.profile_avatars (user_id, url)
select id, avatar_url from public.profiles where avatar_url is not null and avatar_url <> ''
on conflict do nothing;
insert into public.profile_covers (user_id, url)
select id, cover_url from public.profiles where cover_url is not null and cover_url <> ''
on conflict do nothing;
update public.profiles set avatar_url = null, cover_url = null
 where avatar_url is not null or cover_url is not null;

create or replace function public.can_view_media(p_owner uuid, p_kind text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_owner = auth.uid()
      or public.is_friend(auth.uid(), p_owner)
      or exists (
        select 1 from public.profiles pr
        where pr.id = p_owner
          and (case when p_kind = 'avatar' then pr.avatar_visibility
                    else pr.cover_visibility end) = 'public'
          and (p_kind = 'avatar' or not pr.is_private)
      );
$$;

alter table public.profile_avatars enable row level security;
alter table public.profile_covers enable row level security;

drop policy if exists "avatars read" on public.profile_avatars;
create policy "avatars read" on public.profile_avatars for select to authenticated
  using (public.can_view_media(user_id, 'avatar'));
drop policy if exists "avatars write own" on public.profile_avatars;
create policy "avatars write own" on public.profile_avatars for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "covers read" on public.profile_covers;
create policy "covers read" on public.profile_covers for select to authenticated
  using (public.can_view_media(user_id, 'cover'));
drop policy if exists "covers write own" on public.profile_covers;
create policy "covers write own" on public.profile_covers for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

grant select, insert, update, delete on public.profile_avatars, public.profile_covers to authenticated;

-- 6) من يرى المنشورات (الحساب الخاص يخفي كل شيء عن غير الأصدقاء)
create or replace function public.can_view_post(p_author uuid, p_vis text)
returns boolean language sql stable security definer set search_path = public as $$
  select p_author = auth.uid()
      or public.is_friend(auth.uid(), p_author)
      or (p_vis = 'public'
          and not coalesce((select is_private from public.profiles where id = p_author), false));
$$;

drop policy if exists "posts read" on public.posts;
create policy "posts read" on public.posts for select to authenticated
  using (public.can_view_post(author_id, visibility));

-- الإعجابات والتعليقات تُرى فقط لمن يرى المنشور
drop policy if exists "likes read" on public.likes;
create policy "likes read" on public.likes for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id));
drop policy if exists "comments read" on public.comments;
create policy "comments read" on public.comments for select to authenticated
  using (exists (select 1 from public.posts p where p.id = post_id));

-- القصص: حساب خاص = للأصدقاء فقط
drop policy if exists "stories read" on public.stories;
create policy "stories read" on public.stories for select to authenticated
  using (
    created_at > now() - interval '24 hours'
    and (author_id = auth.uid()
         or (exists (select 1 from public.follows f
                     where f.follower_id = auth.uid() and f.following_id = author_id)
             and public.can_view_post(author_id, 'public')))
  );

-- 7) واجهة المنشورات
create or replace view public.posts_feed
with (security_invoker = true) as
select
  p.id, p.text, p.image_url, p.created_at,
  pr.id as author_id,
  pr.name as author_name,
  pr.handle as author_handle,
  pr.color_value as author_color,
  (select count(*) from public.likes l where l.post_id = p.id)::int as like_count,
  (select count(*) from public.comments c where c.post_id = p.id)::int as comment_count,
  exists (select 1 from public.likes l where l.post_id = p.id and l.user_id = auth.uid()) as liked_by_me,
  p.visibility,
  pa.url as author_avatar,
  p.image_ratio
from public.posts p
join public.profiles pr on pr.id = p.author_id
left join public.profile_avatars pa on pa.user_id = pr.id;

grant select on public.posts_feed to authenticated;

-- 8) إشعارات الصداقة
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('like','comment','follow','mention','message','friend_request','friend_accept'));

-- 9) بطاقة الملف الشخصي لأي مستخدم (تراعي الخصوصية)
create or replace function public.profile_card(p_user uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  r public.profiles%rowtype;
  fr boolean;
  locked boolean;
  st text;
begin
  select * into r from public.profiles where id = p_user;
  if not found then return null; end if;

  fr := (p_user = me) or public.is_friend(me, p_user);
  locked := r.is_private and not fr;

  if p_user = me then st := 'self';
  elsif fr then st := 'friends';
  elsif exists (select 1 from public.friendships
                where requester_id = me and addressee_id = p_user and status = 'pending') then
    st := 'pending_out';
  elsif exists (select 1 from public.friendships
                where requester_id = p_user and addressee_id = me and status = 'pending') then
    st := 'pending_in';
  else st := 'none';
  end if;

  return jsonb_build_object(
    'id', r.id,
    'name', r.name,
    'handle', r.handle,
    'color_value', r.color_value,
    'is_private', r.is_private,
    'locked', locked,
    'bio', case when locked then '' else coalesce(r.bio, '') end,
    'location', case when locked then '' else coalesce(r.location, '') end,
    'created_at', r.created_at,
    'avatar_url', case when public.can_view_media(p_user, 'avatar')
                       then (select url from public.profile_avatars where user_id = p_user) end,
    'cover_url', case when public.can_view_media(p_user, 'cover')
                      then (select url from public.profile_covers where user_id = p_user) end,
    'followers', (select count(*) from public.follows where following_id = p_user),
    'following', (select count(*) from public.follows where follower_id = p_user),
    'friends', (select count(*) from public.friendships
                where status = 'accepted' and (requester_id = p_user or addressee_id = p_user)),
    'posts', case when locked then 0 else
               (select count(*) from public.posts
                where author_id = p_user and public.can_view_post(author_id, visibility)) end,
    'friend_state', st,
    'is_following', exists (select 1 from public.follows
                            where follower_id = me and following_id = p_user)
  );
end;
$$;

-- 10) عمليات الصداقة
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

create or replace function public.friend_respond(p_requester uuid, p_accept boolean)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not_signed_in'; end if;
  if p_accept then
    update public.friendships set status = 'accepted'
     where requester_id = p_requester and addressee_id = me and status = 'pending';
    if found then
      insert into public.notifications (user_id, actor_id, type, body)
      values (p_requester, me, 'friend_accept', '');
    end if;
    return 'friends';
  end if;
  delete from public.friendships
   where requester_id = p_requester and addressee_id = me and status = 'pending';
  return 'none';
end;
$$;

-- إلغاء طلب أرسلته، أو إزالة صديق
create or replace function public.friend_remove(p_other uuid)
returns text language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then raise exception 'not_signed_in'; end if;
  delete from public.friendships
   where (requester_id = me and addressee_id = p_other)
      or (requester_id = p_other and addressee_id = me);
  return 'none';
end;
$$;

grant execute on function public.profile_card(uuid) to authenticated;
grant execute on function public.friend_request(uuid) to authenticated;
grant execute on function public.friend_respond(uuid, boolean) to authenticated;
grant execute on function public.friend_remove(uuid) to authenticated;
