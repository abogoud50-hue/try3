-- update38: "Bawh" (confess / reach-out matching). ASCII only. Safe to run more than once.

-- 1) guest accounts (people who joined from the web only to use Bawh)
alter table public.profiles add column if not exists bawh_guest boolean not null default false;
alter table public.profiles add column if not exists guest_expires_at timestamptz;
alter table public.profiles add column if not exists bawh_hidden boolean not null default false;

-- 2) wishes: private, nobody can read someone else's wish
create table if not exists public.bawh_wishes (
  id uuid primary key default gen_random_uuid(),
  from_id uuid not null references public.profiles(id) on delete cascade,
  to_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('talk','confess','friend','apology')),
  created_at timestamptz not null default now(),
  check (from_id <> to_id),
  unique (from_id, to_id, kind)
);
create index if not exists bawh_wishes_to_idx on public.bawh_wishes(to_id, from_id, kind);
alter table public.bawh_wishes enable row level security;
drop policy if exists "bawh wishes read own" on public.bawh_wishes;
create policy "bawh wishes read own" on public.bawh_wishes for select to authenticated
  using (from_id = auth.uid());
grant select on public.bawh_wishes to authenticated; -- writes only through bawh_send()

-- 3) matches: chat opens at open_at (1 to 5 minutes after the match)
create table if not exists public.bawh_matches (
  id uuid primary key default gen_random_uuid(),
  a_id uuid not null references public.profiles(id) on delete cascade,
  b_id uuid not null references public.profiles(id) on delete cascade,
  kind text not null,
  open_at timestamptz not null,
  opened_at timestamptz,
  created_at timestamptz not null default now(),
  check (a_id <> b_id)
);
create index if not exists bawh_matches_due_idx on public.bawh_matches(open_at) where opened_at is null;
alter table public.bawh_matches enable row level security;
-- no policies: only the functions below touch it

-- 4) mark the caller as a temporary guest (called from the web sign-up flow)
create or replace function public.bawh_mark_guest()
returns void language plpgsql security definer set search_path = public as $$
declare me uuid := auth.uid();
begin
  if me is null then return; end if;
  if coalesce(auth.jwt() -> 'user_metadata' ->> 'bawh', '') = 'true' then
    update public.profiles
       set bawh_guest = true,
           guest_expires_at = coalesce(guest_expires_at, now() + interval '72 hours')
     where id = me
       and not exists (select 1 from public.bawh_matches m where m.a_id = me or m.b_id = me);
  end if;
end $$;
grant execute on function public.bawh_mark_guest() to authenticated;

-- 5) send a wish. Returns 'sent' or 'matched'. Never reveals anything else.
create or replace function public.bawh_send(p_to uuid, p_kind text)
returns text language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  lo uuid; hi uuid;
  delay int;
begin
  if me is null then raise exception 'not signed in'; end if;
  if p_to is null or p_to = me then raise exception 'invalid target'; end if;
  if p_kind not in ('talk','confess','friend','apology') then raise exception 'invalid kind'; end if;
  if not exists (select 1 from public.profiles where id = p_to) then raise exception 'invalid target'; end if;

  -- blocked either way, or the target opted out: behave exactly like a normal send
  if public.is_blocked_pair(me, p_to)
     or exists (select 1 from public.profiles where id = p_to and bawh_hidden) then
    return 'sent';
  end if;

  -- daily limit (anti-harassment)
  if (select count(*) from public.bawh_wishes
       where from_id = me and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'daily limit';
  end if;

  insert into public.bawh_wishes (from_id, to_id, kind) values (me, p_to, p_kind)
  on conflict (from_id, to_id, kind) do nothing;

  if exists (select 1 from public.bawh_wishes
              where from_id = p_to and to_id = me and kind = p_kind) then
    lo := least(me, p_to); hi := greatest(me, p_to);
    if not exists (select 1 from public.bawh_matches
                    where a_id = lo and b_id = hi and kind = p_kind) then
      delay := 60 + floor(random() * 241)::int; -- 60..300 seconds
      insert into public.bawh_matches (a_id, b_id, kind, open_at)
      values (lo, hi, p_kind, now() + make_interval(secs => delay));
      -- a matched guest becomes a normal account (no auto delete)
      update public.profiles set guest_expires_at = null where id in (me, p_to);
    end if;
    return 'matched';
  end if;
  return 'sent';
end $$;
grant execute on function public.bawh_send(uuid, text) to authenticated;

-- 6) my pending wishes count today (for the UI)
create or replace function public.bawh_left_today()
returns int language sql stable security definer set search_path = public as $$
  select greatest(0, 5 - (select count(*)::int from public.bawh_wishes
         where from_id = auth.uid() and created_at > now() - interval '24 hours'));
$$;
grant execute on function public.bawh_left_today() to authenticated;

-- 7) opt out / in
create or replace function public.bawh_set_hidden(p_hidden boolean)
returns void language sql security definer set search_path = public as $$
  update public.profiles set bawh_hidden = p_hidden where id = auth.uid();
$$;
grant execute on function public.bawh_set_hidden(boolean) to authenticated;

-- 8) open chats whose time has come (run every minute by pg_cron)
create or replace function public.bawh_open_due()
returns int language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; txt text;
begin
  for r in
    select * from public.bawh_matches
     where opened_at is null and open_at <= now()
     order by open_at limit 200
     for update skip locked
  loop
    txt := 'bawh:' || r.kind; -- the app shows an Arabic label for this code
    insert into public.messages (sender_id, receiver_id, text)
    values (r.a_id, r.b_id, txt);
    update public.bawh_matches set opened_at = now() where id = r.id;
    n := n + 1;
  end loop;
  return n;
end $$;

-- 9) cleanup: expired unmatched guests, and old unmatched wishes
create or replace function public.bawh_purge()
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from auth.users
   where id in (select id from public.profiles
                 where bawh_guest and guest_expires_at is not null and guest_expires_at < now());
  delete from public.bawh_wishes where created_at < now() - interval '30 days';
end $$;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('bawh-open-due', '* * * * *', 'select public.bawh_open_due()');
    perform cron.schedule('bawh-purge', '17 * * * *', 'select public.bawh_purge()');
  else
    raise notice 'pg_cron is not enabled: enable it in Database > Extensions, then run this file again.';
  end if;
exception when others then
  raise notice 'could not schedule bawh jobs: %', sqlerrm;
end $$;
