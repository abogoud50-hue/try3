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
