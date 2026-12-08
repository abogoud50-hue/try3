-- حذف تعليقات الآخرين على منشوري + حذف إشعاراتي (شغّله مرة واحدة في SQL Editor)

-- 1) يحذف التعليق: صاحبه، أو صاحب المنشور الذي عُلّق عليه
drop policy if exists "comments delete own" on public.comments;
drop policy if exists "comments delete own or post owner" on public.comments;
create policy "comments delete own or post owner" on public.comments
  for delete to authenticated using (
    author_id = auth.uid()
    or exists (
      select 1 from public.posts p
      where p.id = comments.post_id and p.author_id = auth.uid()
    )
  );
grant delete on public.comments to authenticated;

-- 2) حذف إشعاراتي
drop policy if exists "notif delete own" on public.notifications;
create policy "notif delete own" on public.notifications
  for delete to authenticated using (user_id = auth.uid());
grant delete on public.notifications to authenticated;
