-- update13 (ASCII only: safe to paste on mobile)

-- 1) edit visibility of own posts (only this column is updatable)
drop policy if exists "posts update own" on public.posts;
create policy "posts update own" on public.posts
  for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid());
revoke update on public.posts from authenticated;
grant update (visibility) on public.posts to authenticated;

-- 2) post reports
create table if not exists public.post_reports (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.posts(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reason text not null,
  created_at timestamptz not null default now(),
  unique (post_id, reporter_id)
);
alter table public.post_reports enable row level security;

drop policy if exists "post_reports insert own" on public.post_reports;
create policy "post_reports insert own" on public.post_reports
  for insert to authenticated with check (reporter_id = auth.uid());
drop policy if exists "post_reports read own" on public.post_reports;
create policy "post_reports read own" on public.post_reports
  for select to authenticated using (reporter_id = auth.uid());
grant select, insert on public.post_reports to authenticated;
