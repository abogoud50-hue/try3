-- update42: Bawh profile (alias + bio)
alter table public.profiles add column if not exists bawh_alias text;
alter table public.profiles add column if not exists bawh_bio text;

-- the alias + bio are visible only to people I matched with (chat opened)
create or replace function public.bawh_peer(p_other uuid)
returns table(alias text, bio text)
language sql stable security definer set search_path = public as $$
  select nullif(trim(p.bawh_alias), ''), nullif(trim(p.bawh_bio), '')
    from public.profiles p
   where p.id = p_other
     and auth.uid() is not null
     and exists (select 1 from public.bawh_matches m
                  where m.a_id = least(auth.uid(), p_other)
                    and m.b_id = greatest(auth.uid(), p_other)
                    and m.opened_at is not null);
$$;
grant execute on function public.bawh_peer(uuid) to authenticated;
