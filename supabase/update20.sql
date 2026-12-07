-- update20 (ASCII only: safe to paste on mobile)
-- Gender for notification grammar, with an option to hide it.
-- Safe to run more than once.
alter table public.profile_private
  add column if not exists hide_gender boolean not null default false;

create or replace function public.visible_genders(ids uuid[])
returns table (id uuid, gender text)
language sql stable security definer set search_path = public as $$
  select p.id, p.gender from public.profile_private p
  where p.id = any(ids) and p.gender is not null and not p.hide_gender;
$$;

create or replace function public.set_hide_gender(v boolean)
returns void language sql security definer set search_path = public as $$
  update public.profile_private set hide_gender = v where id = auth.uid();
$$;

revoke all on function public.visible_genders(uuid[]) from public, anon;
revoke all on function public.set_hide_gender(boolean) from public, anon;
grant execute on function public.visible_genders(uuid[]) to authenticated;
grant execute on function public.set_hide_gender(boolean) to authenticated;
