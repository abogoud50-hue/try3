-- update33: reactions on chat messages. ASCII only. Safe to run more than once.
-- Run update31.sql and update32.sql first.

create table if not exists public.message_reactions (
  message_id uuid not null references public.messages(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  reaction text not null,
  created_at timestamptz not null default now(),
  primary key (message_id, user_id)
);

alter table public.message_reactions enable row level security;

drop policy if exists "message reactions read" on public.message_reactions;
create policy "message reactions read" on public.message_reactions for select to authenticated
  using (exists (
    select 1 from public.messages m
     where m.id = message_id
       and (m.sender_id = auth.uid() or m.receiver_id = auth.uid())
  ));

grant select on public.message_reactions to authenticated;

-- same reaction again removes it; a different one replaces it
create or replace function public.react_message(p_id uuid, p_reaction text)
returns void language plpgsql security definer set search_path = public as $$
declare cur text;
begin
  if auth.uid() is null then raise exception 'not_allowed'; end if;
  if p_reaction not in ('heart','laugh','wow','sad','angry') then
    raise exception 'invalid_reaction';
  end if;
  if not exists (
    select 1 from public.messages
     where id = p_id and (sender_id = auth.uid() or receiver_id = auth.uid())
  ) then
    raise exception 'not_allowed';
  end if;
  select reaction into cur from public.message_reactions
   where message_id = p_id and user_id = auth.uid();
  if cur = p_reaction then
    delete from public.message_reactions where message_id = p_id and user_id = auth.uid();
  else
    insert into public.message_reactions (message_id, user_id, reaction)
    values (p_id, auth.uid(), p_reaction)
    on conflict (message_id, user_id) do update set reaction = excluded.reaction, created_at = now();
  end if;
end;
$$;
grant execute on function public.react_message(uuid, text) to authenticated;

do $$
begin
  begin alter publication supabase_realtime add table public.message_reactions; exception when duplicate_object then null; end;
end $$;
