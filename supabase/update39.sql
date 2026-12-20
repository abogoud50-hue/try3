-- update39: Bawh match notification, optional e-mail, phone push tokens. ASCII only.
-- Run update38.sql first. Safe to run more than once.

-- 1) new notification type
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('like','comment','reply','follow','mention','message',
                  'friend_request','friend_accept','story_reaction','bawh_match'));
alter table public.notifications add column if not exists wants_email boolean not null default false;

-- 2) optional e-mail on match
alter table public.bawh_wishes add column if not exists notify_email boolean not null default false;
alter table public.bawh_matches add column if not exists a_email boolean not null default false;
alter table public.bawh_matches add column if not exists b_email boolean not null default false;

-- 3) phone push tokens (FCM)
create table if not exists public.device_tokens (
  token text primary key,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  platform text not null default 'android',
  updated_at timestamptz not null default now()
);
create index if not exists device_tokens_user_idx on public.device_tokens(user_id);
alter table public.device_tokens enable row level security;
drop policy if exists "tokens own" on public.device_tokens;
create policy "tokens own" on public.device_tokens for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.device_tokens to authenticated;

-- 4) send a wish (new optional e-mail flag)
drop function if exists public.bawh_send(uuid, text);
create or replace function public.bawh_send(p_to uuid, p_kind text, p_email boolean default false)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  lo uuid; hi uuid;
  delay int;
  other_email boolean;
  lo_email boolean; hi_email boolean;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_to is null or p_to = me then raise exception 'invalid target'; end if;
  if p_kind not in ('talk','confess','friend','apology') then raise exception 'invalid kind'; end if;
  if not exists (select 1 from public.profiles where id = p_to) then raise exception 'invalid target'; end if;

  if public.is_blocked_pair(me, p_to)
     or exists (select 1 from public.profiles where id = p_to and bawh_hidden) then
    return 'sent';
  end if;

  if (select count(*) from public.bawh_wishes
       where from_id = me and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'daily limit';
  end if;

  insert into public.bawh_wishes (from_id, to_id, kind, notify_email)
  values (me, p_to, p_kind, coalesce(p_email, false))
  on conflict (from_id, to_id, kind) do update
    set notify_email = excluded.notify_email;

  select notify_email into other_email from public.bawh_wishes
   where from_id = p_to and to_id = me and kind = p_kind;

  if found then
    lo := least(me, p_to); hi := greatest(me, p_to);
    if not exists (select 1 from public.bawh_matches
                    where a_id = lo and b_id = hi and kind = p_kind) then
      delay := 60 + floor(random() * 241)::int; -- 60..300 seconds
      lo_email := case when lo = me then coalesce(p_email, false) else other_email end;
      hi_email := case when hi = me then coalesce(p_email, false) else other_email end;
      insert into public.bawh_matches (a_id, b_id, kind, open_at, a_email, b_email)
      values (lo, hi, p_kind, now() + make_interval(secs => delay), lo_email, hi_email);
      update public.profiles set guest_expires_at = null where id in (me, p_to);
    end if;
    return 'matched';
  end if;
  return 'sent';
end $$;
grant execute on function public.bawh_send(uuid, text, boolean) to authenticated;

-- 5) open due chats: platform opening message + a separate match notification
create or replace function public.bawh_open_due()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0;
begin
  for r in
    select * from public.bawh_matches
     where opened_at is null and open_at <= now()
     order by open_at limit 200
     for update skip locked
  loop
    -- opening message: stored once; the app draws it as a message from Bawh (not from a user)
    insert into public.messages (sender_id, receiver_id, text)
    values (r.a_id, r.b_id, 'bawh:' || r.kind);
    -- one notification for each side (actor = the other person)
    insert into public.notifications (user_id, actor_id, type, body, wants_email)
    values (r.a_id, r.b_id, 'bawh_match', r.kind, r.a_email),
           (r.b_id, r.a_id, 'bawh_match', r.kind, r.b_email);
    update public.bawh_matches set opened_at = now() where id = r.id;
    n := n + 1;
  end loop;
  return n;
end $$;
