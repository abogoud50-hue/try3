-- update12 (ASCII only: safe to paste on mobile)

-- 1) edit own comments (+ edited mark)
alter table public.comments add column if not exists edited_at timestamptz;

drop policy if exists "comments update own" on public.comments;
create policy "comments update own" on public.comments
  for update to authenticated
  using (author_id = auth.uid()) with check (author_id = auth.uid());
revoke update on public.comments from authenticated;
grant update (text, edited_at) on public.comments to authenticated;

create or replace function public.comments_mark_edited()
returns trigger language plpgsql as $$
begin
  if new.text is distinct from old.text then
    new.edited_at := now();
  end if;
  return new;
end;
$$;
drop trigger if exists comments_mark_edited on public.comments;
create trigger comments_mark_edited before update on public.comments
for each row execute function public.comments_mark_edited();

-- delete own comments (policy exists in setup; re-assert)
drop policy if exists "comments delete own" on public.comments;
create policy "comments delete own" on public.comments
  for delete to authenticated using (author_id = auth.uid());
grant delete on public.comments to authenticated;

-- 2) reply notifications
alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('like','comment','reply','follow','mention','message',
                  'friend_request','friend_accept','story_reaction'));

create or replace function public.notify_on_comment()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid; parent_author uuid;
begin
  select author_id into owner from public.posts where id = new.post_id;
  if new.parent_id is not null then
    select author_id into parent_author from public.comments where id = new.parent_id;
  end if;

  if parent_author is not null and parent_author <> new.author_id then
    insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
    values (parent_author, new.author_id, 'reply', new.post_id, new.id, left(new.text, 80));
  end if;

  if owner is not null and owner <> new.author_id
     and owner is distinct from parent_author then
    insert into public.notifications (user_id, actor_id, type, post_id, comment_id, body)
    values (owner, new.author_id, 'comment', new.post_id, new.id, left(new.text, 80));
  end if;

  perform public.notify_mentions(new.text, new.author_id, new.post_id, new.id,
                                 coalesce(parent_author, owner));
  return new;
end;
$$;

-- 3) public post preview for the share link (visitors without an account)
create or replace function public.public_post(p_id uuid)
returns json language sql stable security definer set search_path = public as $$
  select json_build_object(
    'id', p.id,
    'text', p.text,
    'image_url', p.image_url,
    'image_ratio', p.image_ratio,
    'created_at', p.created_at,
    'author_id', pr.id,
    'author_name', pr.name,
    'author_handle', pr.handle,
    'author_color', pr.color_value,
    'like_count', (select count(*) from public.likes l where l.post_id = p.id),
    'comment_count', (select count(*) from public.comments c where c.post_id = p.id)
  )
  from public.posts p
  join public.profiles pr on pr.id = p.author_id
  where p.id = p_id
    and p.visibility = 'public'
    and coalesce(pr.is_private, false) = false;
$$;
grant execute on function public.public_post(uuid) to anon, authenticated;
