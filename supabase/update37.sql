-- update37: app owner and error log. ASCII only. Safe to run more than once.

create table if not exists public.app_owners (
  user_id uuid primary key references auth.users(id) on delete cascade
);
alter table public.app_owners enable row level security; -- no policies: SQL editor only

create or replace function public.is_app_owner()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.app_owners where user_id = auth.uid());
$$;
grant execute on function public.is_app_owner() to authenticated;

create table if not exists public.app_errors (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid(),
  message text not null check (length(message) <= 600),
  stack text check (length(stack) <= 2500),
  platform text check (length(platform) <= 20),
  created_at timestamptz not null default now()
);
alter table public.app_errors enable row level security;
grant select, insert, delete on public.app_errors to authenticated;

drop policy if exists "errors insert" on public.app_errors;
create policy "errors insert" on public.app_errors for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists "errors owner read" on public.app_errors;
create policy "errors owner read" on public.app_errors for select to authenticated
  using (public.is_app_owner());
drop policy if exists "errors owner delete" on public.app_errors;
create policy "errors owner delete" on public.app_errors for delete to authenticated
  using (public.is_app_owner());

-- Make yourself the owner (put your own email, then run this line once):
--   insert into public.app_owners select id from auth.users where email = 'YOUR_EMAIL' on conflict do nothing;
