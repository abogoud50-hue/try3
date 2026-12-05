-- ===== MARAM: صورة الملف الشخصي + الخلفية + الموقع =====
-- آمن للتشغيل أكثر من مرة. نفّذه في Supabase ← SQL Editor قبل رفع النسخة الجديدة.

-- 1) أعمدة جديدة في الملف الشخصي
alter table public.profiles add column if not exists avatar_url text;
alter table public.profiles add column if not exists cover_url text;
alter table public.profiles add column if not exists location text not null default '';

alter table public.profiles drop constraint if exists profiles_location_len;
alter table public.profiles add constraint profiles_location_len
  check (char_length(location) <= 60) not valid;

alter table public.profiles drop constraint if exists profiles_bio_len;
alter table public.profiles add constraint profiles_bio_len
  check (char_length(bio) <= 160) not valid;

-- 2) تخزين صور الملف الشخصي والخلفية
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('profile-images', 'profile-images', true, 5242880,
        array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif'];

drop policy if exists "profile images read" on storage.objects;
create policy "profile images read" on storage.objects for select
  using (bucket_id = 'profile-images');

drop policy if exists "profile images insert own" on storage.objects;
create policy "profile images insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'profile-images'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "profile images delete own" on storage.objects;
create policy "profile images delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'profile-images'
         and (storage.foldername(name))[1] = auth.uid()::text);

-- 3) واجهة المنشورات + صورة الكاتب
create or replace view public.posts_feed
with (security_invoker = true) as
select
  p.id, p.text, p.image_url, p.created_at,
  pr.id as author_id,
  pr.name as author_name,
  pr.handle as author_handle,
  pr.color_value as author_color,
  (select count(*) from public.likes l where l.post_id = p.id)::int as like_count,
  (select count(*) from public.comments c where c.post_id = p.id)::int as comment_count,
  exists (select 1 from public.likes l where l.post_id = p.id and l.user_id = auth.uid()) as liked_by_me,
  p.visibility,
  pr.avatar_url as author_avatar
from public.posts p
join public.profiles pr on pr.id = p.author_id;

grant select on public.posts_feed to authenticated;
