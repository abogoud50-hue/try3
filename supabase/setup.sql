-- ===== MARAM: إعداد Supabase الكامل (آمن للتشغيل أكثر من مرة) =====

-- 1) الجداول الأساسية
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  name text not null default 'مستخدم',
  handle text not null unique,
  bio text not null default '',
  color_value bigint not null default 4285152752,
  created_at timestamptz not null default now()
);

create table if not exists public.posts (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 280),
  image_url text,
  created_at timestamptz not null default now()
);

create table if not exists public.likes (
  post_id uuid not null references public.posts(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (post_id, user_id)
);
alter table public.likes add column if not exists created_at timestamptz not null default now();

create table if not exists public.comments (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 500),
  created_at timestamptz not null default now()
);
create index if not exists comments_post_idx on public.comments(post_id, created_at);

create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  receiver_id uuid not null references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 1000),
  read_at timestamptz,
  created_at timestamptz not null default now(),
  check (sender_id <> receiver_id)
);
create index if not exists messages_pair_idx on public.messages(sender_id, receiver_id, created_at);
create index if not exists messages_receiver_idx on public.messages(receiver_id, created_at);

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  actor_id uuid not null references public.profiles(id) on delete cascade,
  type text not null,
  post_id uuid references public.posts(id) on delete cascade,
  body text not null default '',
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.notifications add column if not exists body text not null default '';
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications
  add constraint notifications_type_check
  check (type in ('like','comment','follow','mention','message'));
create index if not exists notifications_user_idx on public.notifications(user_id, created_at desc);

-- 2) إنشاء الملف الشخصي عند التسجيل
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare h text;
begin
  h := lower(coalesce(nullif(new.raw_user_meta_data->>'handle',''), split_part(new.email,'@',1)));
  if exists (select 1 from public.profiles where handle = h) then
    h := h || floor(random()*1000)::int::text;
  end if;
  insert into public.profiles (id, name, handle, color_value)
  values (
    new.id,
    coalesce(nullif(new.raw_user_meta_data->>'name',''), 'مستخدم'),
    h,
    coalesce((new.raw_user_meta_data->>'color')::bigint, 4285152752)
  );
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- 3) الإشعارات التلقائية: إعجاب / تعليق / رسالة
create or replace function public.notify_on_like()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if owner is not null and owner <> new.user_id
     and not exists (
       select 1 from public.notifications
       where user_id = owner and actor_id = new.user_id
         and post_id = new.post_id and type = 'like'
     ) then
    insert into public.notifications (user_id, actor_id, type, post_id, body)
    values (owner, new.user_id, 'like', new.post_id, 'أعجب بمنشورك');
  end if;
  return new;
end;
$$;

create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if owner is not null and owner <> new.author_id then
    insert into public.notifications (user_id, actor_id, type, post_id, body)
    values (owner, new.author_id, 'comment', new.post_id,
            'علّق على منشورك: ' || left(new.text, 80));
  end if;
  return new;
end;
$$;

create or replace function public.notify_on_message()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.receiver_id <> new.sender_id then
    insert into public.notifications (user_id, actor_id, type, body)
    values (new.receiver_id, new.sender_id, 'message',
            'أرسل لك رسالة: ' || left(new.text, 80));
  end if;
  return new;
end;
$$;

drop trigger if exists on_like_created on public.likes;
create trigger on_like_created after insert on public.likes
for each row execute function public.notify_on_like();

drop trigger if exists on_comment_created on public.comments;
create trigger on_comment_created after insert on public.comments
for each row execute function public.notify_on_comment();

drop trigger if exists on_message_created on public.messages;
create trigger on_message_created after insert on public.messages
for each row execute function public.notify_on_message();

-- 4) واجهة المنشورات (مع عدد التعليقات الحقيقي)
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
  exists (select 1 from public.likes l where l.post_id = p.id and l.user_id = auth.uid()) as liked_by_me
from public.posts p
join public.profiles pr on pr.id = p.author_id;

grant select on public.posts_feed to authenticated;

-- 5) الأمان RLS
alter table public.profiles      enable row level security;
alter table public.posts         enable row level security;
alter table public.likes         enable row level security;
alter table public.comments      enable row level security;
alter table public.messages      enable row level security;
alter table public.notifications enable row level security;

drop policy if exists "profiles read" on public.profiles;
create policy "profiles read" on public.profiles for select to authenticated using (true);
drop policy if exists "profiles update own" on public.profiles;
create policy "profiles update own" on public.profiles for update to authenticated
  using (id = auth.uid()) with check (id = auth.uid());

drop policy if exists "posts read" on public.posts;
create policy "posts read" on public.posts for select to authenticated using (true);
drop policy if exists "posts insert own" on public.posts;
create policy "posts insert own" on public.posts for insert to authenticated with check (author_id = auth.uid());
drop policy if exists "posts delete own" on public.posts;
create policy "posts delete own" on public.posts for delete to authenticated using (author_id = auth.uid());

drop policy if exists "likes read" on public.likes;
create policy "likes read" on public.likes for select to authenticated using (true);
drop policy if exists "likes insert own" on public.likes;
create policy "likes insert own" on public.likes for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "likes delete own" on public.likes;
create policy "likes delete own" on public.likes for delete to authenticated using (user_id = auth.uid());

drop policy if exists "comments read" on public.comments;
create policy "comments read" on public.comments for select to authenticated using (true);
drop policy if exists "comments insert own" on public.comments;
create policy "comments insert own" on public.comments for insert to authenticated with check (author_id = auth.uid());
drop policy if exists "comments delete own" on public.comments;
create policy "comments delete own" on public.comments for delete to authenticated using (author_id = auth.uid());

drop policy if exists "messages read own" on public.messages;
create policy "messages read own" on public.messages for select to authenticated
  using (sender_id = auth.uid() or receiver_id = auth.uid());
drop policy if exists "messages insert own" on public.messages;
create policy "messages insert own" on public.messages for insert to authenticated
  with check (sender_id = auth.uid());
drop policy if exists "messages mark read" on public.messages;
create policy "messages mark read" on public.messages for update to authenticated
  using (receiver_id = auth.uid()) with check (receiver_id = auth.uid());
revoke update on public.messages from authenticated;
grant update (read_at) on public.messages to authenticated;

drop policy if exists "notif read own" on public.notifications;
create policy "notif read own" on public.notifications for select to authenticated
  using (user_id = auth.uid());
drop policy if exists "notif update own" on public.notifications;
create policy "notif update own" on public.notifications for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
revoke update on public.notifications from authenticated;
grant update (is_read) on public.notifications to authenticated;

-- 5.1) صلاحيات الجداول
grant select, insert, delete on public.posts, public.likes, public.comments to authenticated;
grant select, insert on public.messages to authenticated;
grant select on public.notifications to authenticated;
grant select, update on public.profiles to authenticated;

-- 6) التحديث الفوري Realtime
do $$
begin
  begin alter publication supabase_realtime add table public.notifications; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.messages;      exception when duplicate_object then null; end;
end $$;

-- ===== MARAM: تحديث (قصص + متابعة + خصوصية المنشورات + إشعارات) =====

-- 1) المتابعة
create table if not exists public.follows (
  follower_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  following_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (follower_id, following_id),
  check (follower_id <> following_id)
);
create index if not exists follows_following_idx on public.follows(following_id);

-- 2) القصص (تظهر 24 ساعة)
create table if not exists public.stories (
  id uuid primary key default gen_random_uuid(),
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 200),
  created_at timestamptz not null default now()
);
create index if not exists stories_author_idx on public.stories(author_id, created_at desc);

-- 3) خصوصية المنشورات: public = للجميع، friends = للأصدقاء (متابعة متبادلة)
alter table public.posts add column if not exists visibility text not null default 'public';
alter table public.posts drop constraint if exists posts_visibility_check;
alter table public.posts add constraint posts_visibility_check
  check (visibility in ('public','friends'));

create or replace function public.is_friend(a uuid, b uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.follows where follower_id = a and following_id = b)
     and exists (select 1 from public.follows where follower_id = b and following_id = a);
$$;

-- 4) الإشعارات: ربط بالتعليق + إلغاء إشعارات الرسائل
alter table public.notifications
  add column if not exists comment_id uuid references public.comments(id) on delete cascade;

drop trigger if exists on_message_created on public.messages;
drop function if exists public.notify_on_message();
delete from public.notifications where type = 'message';
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('like','comment','follow','mention'));

create or replace function public.notify_on_like()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if owner is not null and owner <> new.user_id
     and not exists (
       select 1 from public.notifications
       where user_id = owner and actor_id = new.user_id
         and post_id = new.post_id and type = 'like'
     ) then
    insert into public.notifications (user_id, actor_id, type, post_id, body)
    values (owner, new.user_id, 'like', new.post_id, '');
  end if;
  return new;
end;
$$;

create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if owner is not null and owner <> new.author_id then
    insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
    values (owner, new.author_id, 'comment', new.post_id, new.id, left(new.text, 80));
  end if;
  return new;
end;
$$;

create or replace function public.notify_on_follow()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not exists (
    select 1 from public.notifications
    where user_id = new.following_id and actor_id = new.follower_id and type = 'follow'
  ) then
    insert into public.notifications (user_id, actor_id, type, body)
    values (new.following_id, new.follower_id, 'follow', '');
  end if;
  return new;
end;
$$;

drop trigger if exists on_follow_created on public.follows;
create trigger on_follow_created after insert on public.follows
for each row execute function public.notify_on_follow();

-- 5) واجهة المنشورات (مع الخصوصية)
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
  p.visibility
from public.posts p
join public.profiles pr on pr.id = p.author_id;

grant select on public.posts_feed to authenticated;

-- 6) الأمان RLS
alter table public.follows enable row level security;
alter table public.stories enable row level security;

drop policy if exists "posts read" on public.posts;
create policy "posts read" on public.posts for select to authenticated
  using (visibility = 'public' or author_id = auth.uid()
         or public.is_friend(auth.uid(), author_id));

drop policy if exists "likes insert own" on public.likes;
create policy "likes insert own" on public.likes for insert to authenticated
  with check (user_id = auth.uid()
              and exists (select 1 from public.posts p where p.id = post_id));

drop policy if exists "comments insert own" on public.comments;
create policy "comments insert own" on public.comments for insert to authenticated
  with check (author_id = auth.uid()
              and exists (select 1 from public.posts p where p.id = post_id));

drop policy if exists "follows read" on public.follows;
create policy "follows read" on public.follows for select to authenticated
  using (follower_id = auth.uid() or following_id = auth.uid());
drop policy if exists "follows insert own" on public.follows;
create policy "follows insert own" on public.follows for insert to authenticated
  with check (follower_id = auth.uid());
drop policy if exists "follows delete own" on public.follows;
create policy "follows delete own" on public.follows for delete to authenticated
  using (follower_id = auth.uid());

-- القصص: أرى قصصي + قصص من أتابعهم فقط (ومن يتابعني يرى قصصي)
drop policy if exists "stories read" on public.stories;
create policy "stories read" on public.stories for select to authenticated
  using (
    created_at > now() - interval '24 hours'
    and (author_id = auth.uid()
         or exists (select 1 from public.follows f
                    where f.follower_id = auth.uid() and f.following_id = author_id))
  );
drop policy if exists "stories insert own" on public.stories;
create policy "stories insert own" on public.stories for insert to authenticated
  with check (author_id = auth.uid());
drop policy if exists "stories delete own" on public.stories;
create policy "stories delete own" on public.stories for delete to authenticated
  using (author_id = auth.uid());

grant select, insert, delete on public.follows, public.stories to authenticated;

-- ===== MARAM: صور المنشورات + الذكر (@يوزر) =====

-- 1) تخزين الصور
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('post-images', 'post-images', true, 5242880,
        array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif'];

drop policy if exists "post images read" on storage.objects;
create policy "post images read" on storage.objects for select
  using (bucket_id = 'post-images');

drop policy if exists "post images insert own" on storage.objects;
create policy "post images insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'post-images'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "post images delete own" on storage.objects;
create policy "post images delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'post-images'
         and (storage.foldername(name))[1] = auth.uid()::text);

-- 2) الذكر: @username فقط (يوزر الحساب)
create or replace function public.notify_mentions(
  p_text text, p_actor uuid, p_post uuid, p_comment uuid, p_exclude uuid
) returns void language plpgsql security definer set search_path = public as $$
declare
  h text;
  target uuid;
  pauthor uuid;
  vis text;
begin
  select author_id, visibility into pauthor, vis from public.posts where id = p_post;
  if pauthor is null then return; end if;

  for h in
    select distinct lower(x[1])
    from (select regexp_matches(p_text, '@([A-Za-z0-9_]{3,20})', 'g') as x) t
  loop
    select id into target from public.profiles where handle = h;
    if target is not null
       and target <> p_actor
       and target is distinct from p_exclude
       and (vis = 'public' or target = pauthor or public.is_friend(pauthor, target)) then
      insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
      values (target, p_actor, 'mention', p_post, p_comment, left(p_text, 80));
    end if;
  end loop;
end;
$$;

create or replace function public.notify_on_post_mention()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify_mentions(new.text, new.author_id, new.id, null, null);
  return new;
end;
$$;

drop trigger if exists on_post_mention on public.posts;
create trigger on_post_mention after insert on public.posts
for each row execute function public.notify_on_post_mention();

create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if owner is not null and owner <> new.author_id then
    insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
    values (owner, new.author_id, 'comment', new.post_id, new.id, left(new.text, 80));
  end if;
  perform public.notify_mentions(new.text, new.author_id, new.post_id, new.id, owner);
  return new;
end;
$$;

-- ===== MARAM: إنشاء الحساب (اسم + ميلاد + يوزر) وتسجيل الدخول باليوزر =====

-- 1) تاريخ الميلاد في جدول خاص (لا يراه إلا صاحبه)
create table if not exists public.profile_private (
  id uuid primary key references public.profiles(id) on delete cascade,
  birth_date date
);
alter table public.profile_private enable row level security;
drop policy if exists "private read own" on public.profile_private;
create policy "private read own" on public.profile_private for select to authenticated
  using (id = auth.uid());
grant select on public.profile_private to authenticated;

-- 2) قواعد اليوزر والاسم (تُطبَّق على الحسابات الجديدة)
alter table public.profiles drop constraint if exists profiles_handle_format;
alter table public.profiles add constraint profiles_handle_format
  check (handle ~ '^[a-z0-9]{3,20}$') not valid;

alter table public.profiles drop constraint if exists profiles_name_format;
alter table public.profiles add constraint profiles_name_format
  check (name ~ '^[ء-يA-Za-z ]{1,60}$') not valid;

-- 3) إنشاء الملف الشخصي عند التسجيل (تنظيف الاسم واليوزر)
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  h text;
  n text;
  b date;
begin
  h := lower(regexp_replace(
         coalesce(nullif(new.raw_user_meta_data->>'handle',''), split_part(new.email,'@',1)),
         '[^A-Za-z0-9]', '', 'g'));
  if char_length(h) < 3 then h := 'user' || floor(random()*100000)::int::text; end if;
  h := left(h, 20);
  while exists (select 1 from public.profiles where handle = h) loop
    h := left(h, 16) || floor(random()*10000)::int::text;
  end loop;

  n := btrim(regexp_replace(coalesce(new.raw_user_meta_data->>'name',''), '[^ء-يA-Za-z ]', '', 'g'));
  if n = '' then n := 'مستخدم'; end if;
  n := left(n, 60);

  begin
    b := (new.raw_user_meta_data->>'birth_date')::date;
  exception when others then
    b := null;
  end;

  insert into public.profiles (id, name, handle, color_value)
  values (
    new.id, n, h,
    coalesce((new.raw_user_meta_data->>'color')::bigint, 4285152752)
  );
  if b is not null then
    insert into public.profile_private (id, birth_date) values (new.id, b);
  end if;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

-- 4) التحقق من توفر اليوزر + الدخول باليوزر
create or replace function public.handle_available(h text)
returns boolean language sql security definer stable set search_path = public as $$
  select not exists (select 1 from public.profiles where handle = lower(h));
$$;

create or replace function public.login_email_for(identifier text)
returns text language sql security definer stable set search_path = public, auth as $$
  select u.email::text
  from public.profiles p
  join auth.users u on u.id = p.id
  where p.handle = lower(identifier)
  limit 1;
$$;

revoke all on function public.handle_available(text) from public;
revoke all on function public.login_email_for(text) from public;
grant execute on function public.handle_available(text) to anon, authenticated;
grant execute on function public.login_email_for(text) to anon, authenticated;

-- 5) الذكر: حروف وأرقام فقط
create or replace function public.notify_mentions(
  p_text text, p_actor uuid, p_post uuid, p_comment uuid, p_exclude uuid
) returns void language plpgsql security definer set search_path = public as $$
declare
  h text;
  target uuid;
  pauthor uuid;
  vis text;
begin
  select author_id, visibility into pauthor, vis from public.posts where id = p_post;
  if pauthor is null then return; end if;

  for h in
    select distinct lower(x[1])
    from (select regexp_matches(p_text, '@([A-Za-z0-9]{3,20})', 'g') as x) t
  loop
    select id into target from public.profiles where handle = h;
    if target is not null
       and target <> p_actor
       and target is distinct from p_exclude
       and (vis = 'public' or target = pauthor or public.is_friend(pauthor, target)) then
      insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
      values (target, p_actor, 'mention', p_post, p_comment, left(p_text, 80));
    end if;
  end loop;
end;
$$;

-- ===== MARAM: صورة الملف الشخصي + الخلفية + الموقع =====
-- آمن للتشغيل أكثر من مرة. نفّذه في Supabase ← SQL Editor قبل رفع النسخة الجديدة.

-- 1) أعمدة جديدة في الملف الشخصي
alter table public.profiles add column if not exists avatar_url text;
alter table public.profiles add column if not exists cover_url text;
alter table public.profiles add column if not exists location text not null default '';

alter table public.profiles drop constraint if exists profiles_location_len;
alter table public.profiles add constraint profiles_location_len
  check (char_length(location) <= 60) not valid;

alter table public.profiles drop constraint if exists profiles_bio_len;
alter table public.profiles add constraint profiles_bio_len
  check (char_length(bio) <= 160) not valid;

-- 2) تخزين صور الملف الشخصي والخلفية
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-images', 'profile-images', true, 5242880,
        array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif'];

drop policy if exists "profile images read" on storage.objects;
create policy "profile images read" on storage.objects for select
  using (bucket_id = 'profile-images');

drop policy if exists "profile images insert own" on storage.objects;
create policy "profile images insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'profile-images'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "profile images delete own" on storage.objects;
create policy "profile images delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'profile-images'
         and (storage.foldername(name))[1] = auth.uid()::text);

-- 3) واجهة المنشورات + صورة الكاتب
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
  pr.avatar_url as author_avatar
from public.posts p
join public.profiles pr on pr.id = p.author_id;

grant select on public.posts_feed to authenticated;

-- ===== MARAM: التحقق من بيانات التسجيل على مستوى الخادم =====
-- يرفض إنشاء أي حساب بيانات تسجيله غير صحيحة حتى لو تجاوز واجهة التطبيق:
--   • الاسم ثلاثي كامل بلغة واحدة (عربية فقط أو إنجليزية فقط)
--   • العمر 15 سنة أو أكثر
--   • الموافقة على الشروط وتأكيد العمر
-- آمن للتشغيل أكثر من مرة.

alter table public.profile_private
  add column if not exists terms_accepted_at timestamptz;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  h text;
  n text;
  b date;
begin
  -- 1) الاسم: ثلاثة أجزاء بلغة واحدة
  n := btrim(regexp_replace(coalesce(new.raw_user_meta_data->>'name', ''), '\s+', ' ', 'g'));
  if n !~ '^[ء-ي]{2,18}( [ء-ي]{2,18}){2}$'
     and n !~ '^[A-Za-z]{2,18}( [A-Za-z]{2,18}){2}$' then
    raise exception 'invalid_name: الاسم يجب أن يكون ثلاثياً بلغة واحدة';
  end if;

  -- 2) تاريخ الميلاد والعمر (15 سنة فأكثر)
  begin
    b := (new.raw_user_meta_data->>'birth_date')::date;
  exception when others then
    b := null;
  end;
  if b is null
     or b < date '1900-01-01'
     or b > (current_date - interval '15 years')::date then
    raise exception 'invalid_birth_date: العمر أقل من 15 سنة أو التاريخ غير صحيح';
  end if;

  -- 3) الموافقات
  if coalesce(new.raw_user_meta_data->>'terms_accepted', '') <> 'true'
     or coalesce(new.raw_user_meta_data->>'age_confirmed', '') <> 'true' then
    raise exception 'consent_required: يجب الموافقة على الشروط وتأكيد العمر';
  end if;

  -- 4) اسم المستخدم
  h := lower(regexp_replace(
         coalesce(nullif(new.raw_user_meta_data->>'handle',''), split_part(new.email,'@',1)),
         '[^A-Za-z0-9]', '', 'g'));
  if char_length(h) < 3 then h := 'user' || floor(random()*100000)::int::text; end if;
  h := left(h, 20);
  while exists (select 1 from public.profiles where handle = h) loop
    h := left(h, 16) || floor(random()*10000)::int::text;
  end loop;

  insert into public.profiles (id, name, handle, color_value)
  values (
    new.id, n, h,
    coalesce((new.raw_user_meta_data->>'color')::bigint, 4285152752)
  );
  insert into public.profile_private (id, birth_date, terms_accepted_at)
  values (new.id, b, now());
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
after insert on auth.users
for each row execute function public.handle_new_user();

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
