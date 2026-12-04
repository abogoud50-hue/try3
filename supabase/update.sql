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
