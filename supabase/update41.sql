-- update41: Bawh kinds (miss/talk/confess), confession note, sent-wishes log.

-- 1) allow the new kind 'miss', add confession note
alter table public.bawh_wishes drop constraint if exists bawh_wishes_kind_check;
alter table public.bawh_wishes add constraint bawh_wishes_kind_check
  check (kind in ('talk','confess','friend','apology','miss'));
alter table public.bawh_wishes add column if not exists note text;

-- 2) send a wish (note is only stored for the sender's own record)
drop function if exists public.bawh_send(uuid, text, boolean);
create or replace function public.bawh_send(
  p_to uuid, p_kind text, p_email boolean default false, p_note text default null)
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
  if p_kind not in ('talk','confess','miss') then raise exception 'invalid kind'; end if;
  if not exists (select 1 from public.profiles where id = p_to) then raise exception 'invalid target'; end if;

  if public.is_blocked_pair(me, p_to)
     or exists (select 1 from public.profiles where id = p_to and bawh_hidden) then
    return 'sent';
  end if;

  if (select count(*) from public.bawh_wishes
       where from_id = me and created_at > now() - interval '24 hours') >= 5 then
    raise exception 'daily limit';
  end if;

  insert into public.bawh_wishes (from_id, to_id, kind, notify_email, note)
  values (me, p_to, p_kind, coalesce(p_email, false), left(nullif(trim(p_note), ''), 500))
  on conflict (from_id, to_id, kind) do update
    set notify_email = excluded.notify_email,
        note = coalesce(excluded.note, public.bawh_wishes.note);

  select notify_email into other_email from public.bawh_wishes
   where from_id = p_to and to_id = me and kind = p_kind;

  if found then
    lo := least(me, p_to); hi := greatest(me, p_to);
    if not exists (select 1 from public.bawh_matches
                    where a_id = lo and b_id = hi and kind = p_kind) then
      delay := 60 + floor(random() * 241)::int;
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
grant execute on function public.bawh_send(uuid, text, boolean, text) to authenticated;

-- 3) my sent wishes with status (no cancel)
create or replace function public.bawh_my_wishes()
returns table(id uuid, to_id uuid, name text, handle text, color_value bigint,
              kind text, note text, created_at timestamptz, matched boolean)
language sql stable security definer set search_path = public as $$
  select w.id, w.to_id, p.name, p.handle, p.color_value, w.kind, w.note, w.created_at,
         exists (select 1 from public.bawh_matches m
                  where m.a_id = least(w.from_id, w.to_id)
                    and m.b_id = greatest(w.from_id, w.to_id)
                    and m.kind = w.kind)
    from public.bawh_wishes w
    join public.profiles p on p.id = w.to_id
   where w.from_id = auth.uid()
   order by w.created_at desc;
$$;
grant execute on function public.bawh_my_wishes() to authenticated;

-- 4) keep the sent-wishes log: purge no longer deletes old wishes
create or replace function public.bawh_purge()
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from auth.users
   where id in (select id from public.profiles
                 where bawh_guest and guest_expires_at is not null and guest_expires_at < now());
end $$;
