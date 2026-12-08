-- بلاغات التعليقات (شغّله مرة واحدة في SQL Editor)
create table if not exists public.comment_reports (
  id uuid primary key default gen_random_uuid(),
  comment_id uuid not null references public.comments(id) on delete cascade,
  reporter_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  reason text not null,
  created_at timestamptz not null default now(),
  unique (comment_id, reporter_id)
);
alter table public.comment_reports enable row level security;

drop policy if exists "comment_reports insert own" on public.comment_reports;
create policy "comment_reports insert own" on public.comment_reports
  for insert to authenticated with check (reporter_id = auth.uid());
drop policy if exists "comment_reports read own" on public.comment_reports;
create policy "comment_reports read own" on public.comment_reports
  for select to authenticated using (reporter_id = auth.uid());
grant select, insert on public.comment_reports to authenticated;
