-- ===== MARAM: صور المنشورات + الذكر (@يوزر) =====

-- 1) تخزين الصور
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('post-images', 'post-images', true, 5242880,
        array['image/jpeg','image/png','image/webp','image/gif'])
on conflict (id) do update
  set public = true,
      file_size_limit = 5242880,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif'];

drop policy if exists "post images read" on storage.objects;
create policy "post images read" on storage.objects for select
  using (bucket_id = 'post-images');

drop policy if exists "post images insert own" on storage.objects;
create policy "post images insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'post-images'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "post images delete own" on storage.objects;
create policy "post images delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'post-images'
         and (storage.foldername(name))[1] = auth.uid()::text);

-- 2) الذكر: @username فقط (يوزر الحساب)
create or replace function public.notify_mentions(
  p_text text, p_actor uuid, p_post uuid, p_comment uuid, p_exclude uuid
) returns void language plpgsql security definer set search_path = public as $$
declare
  h text;
  target uuid;
  pauthor uuid;
  vis text;
begin
  select author_id, visibility into pauthor, vis from public.posts where id = p_post;
  if pauthor is null then return; end if;

  for h in
    select distinct lower(x[1])
    from (select regexp_matches(p_text, '@([A-Za-z0-9_]{3,20})', 'g') as x) t
  loop
    select id into target from public.profiles where handle = h;
    if target is not null
       and target <> p_actor
       and target is distinct from p_exclude
       and (vis = 'public' or target = pauthor or public.is_friend(pauthor, target)) then
      insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
      values (target, p_actor, 'mention', p_post, p_comment, left(p_text, 80));
    end if;
  end loop;
end;
$$;

create or replace function public.notify_on_post_mention()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  perform public.notify_mentions(new.text, new.author_id, new.id, null, null);
  return new;
end;
$$;

drop trigger if exists on_post_mention on public.posts;
create trigger on_post_mention after insert on public.posts
for each row execute function public.notify_on_post_mention();

create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if owner is not null and owner <> new.author_id then
    insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
    values (owner, new.author_id, 'comment', new.post_id, new.id, left(new.text, 80));
  end if;
  perform public.notify_mentions(new.text, new.author_id, new.post_id, new.id, owner);
  return new;
end;
$$;
