-- ===== MARAM: المجتمعات (لتبويب «المجتمعات» في البحث الشامل) =====
-- نفّذه في Supabase ← SQL Editor. آمن للتشغيل أكثر من مرة.
-- ملاحظة: هذا يجهّز الجداول والصلاحيات فقط (القراءة والبحث).
-- واجهة إنشاء مجتمع / الانضمام إليه غير موجودة بعد في التطبيق.

create table if not exists public.communities (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(name) between 2 and 60),
  description text not null default '' check (char_length(description) <= 280),
  created_by uuid default auth.uid() references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);
create index if not exists communities_name_idx on public.communities (lower(name));

create table if not exists public.community_members (
  community_id uuid not null references public.communities(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (community_id, user_id)
);
create index if not exists community_members_user_idx on public.community_members (user_id);

alter table public.communities enable row level security;
alter table public.community_members enable row level security;

drop policy if exists "communities read" on public.communities;
create policy "communities read" on public.communities for select to authenticated
  using (true);
drop policy if exists "communities insert own" on public.communities;
create policy "communities insert own" on public.communities for insert to authenticated
  with check (created_by = auth.uid());
drop policy if exists "communities update own" on public.communities;
create policy "communities update own" on public.communities for update to authenticated
  using (created_by = auth.uid()) with check (created_by = auth.uid());
drop policy if exists "communities delete own" on public.communities;
create policy "communities delete own" on public.communities for delete to authenticated
  using (created_by = auth.uid());

drop policy if exists "community members read" on public.community_members;
create policy "community members read" on public.community_members for select to authenticated
  using (true);
drop policy if exists "community members join" on public.community_members;
create policy "community members join" on public.community_members for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists "community members leave" on public.community_members;
create policy "community members leave" on public.community_members for delete to authenticated
  using (user_id = auth.uid());

grant select, insert, update, delete on public.communities to authenticated;
grant select, insert, delete on public.community_members to authenticated;
