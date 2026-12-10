-- update32: whisper messages and a shared theme per chat. ASCII only. Safe to run more than once.
-- Run update31.sql first.

-- 1) whisper messages: blurred for the receiver until held, then they vanish.
alter table public.messages add column if not exists whisper boolean not null default false;
alter table public.messages add column if not exists whisper_seen_at timestamptz;

create or replace function public.mark_whisper_seen(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.messages
     set whisper_seen_at = now(),
         text = '*',
         read_at = coalesce(read_at, now())
   where id = p_id
     and receiver_id = auth.uid()
     and whisper
     and whisper_seen_at is null;
end;
$$;
grant execute on function public.mark_whisper_seen(uuid) to authenticated;

-- 2) one shared theme for each pair of users
create table if not exists public.chat_themes (
  user_a uuid not null references public.profiles(id) on delete cascade,
  user_b uuid not null references public.profiles(id) on delete cascade,
  theme text not null default 'default',
  updated_by uuid references public.profiles(id) on delete set null,
  updated_at timestamptz not null default now(),
  primary key (user_a, user_b),
  check (user_a < user_b)
);

alter table public.chat_themes enable row level security;

drop policy if exists "chat themes read own" on public.chat_themes;
create policy "chat themes read own" on public.chat_themes for select to authenticated
  using (auth.uid() = user_a or auth.uid() = user_b);

grant select on public.chat_themes to authenticated;

create or replace function public.set_chat_theme(p_other uuid, p_theme text)
returns void language plpgsql security definer set search_path = public as $$
declare a uuid; b uuid;
begin
  if auth.uid() is null or p_other is null or p_other = auth.uid() then
    raise exception 'not_allowed';
  end if;
  if p_theme not in ('default','ramadan','blue','national','night') then
    raise exception 'invalid_theme';
  end if;
  a := least(auth.uid(), p_other);
  b := greatest(auth.uid(), p_other);
  insert into public.chat_themes (user_a, user_b, theme, updated_by, updated_at)
  values (a, b, p_theme, auth.uid(), now())
  on conflict (user_a, user_b)
  do update set theme = excluded.theme, updated_by = excluded.updated_by, updated_at = now();
end;
$$;
grant execute on function public.set_chat_theme(uuid, text) to authenticated;

do $$
begin
  begin alter publication supabase_realtime add table public.chat_themes; exception when duplicate_object then null; end;
end $$;
