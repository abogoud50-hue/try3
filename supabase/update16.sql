-- update16 (ASCII only: safe to paste on mobile)
-- post reactions: heart | laugh | wow | sad | angry
-- old likes become hearts

alter table public.likes add column if not exists reaction text not null default 'heart';
alter table public.likes drop constraint if exists likes_reaction_check;
alter table public.likes add constraint likes_reaction_check
  check (reaction in ('heart','laugh','wow','sad','angry'));

-- allow changing my own reaction
grant update on public.likes to authenticated;
drop policy if exists "likes update own" on public.likes;
create policy "likes update own" on public.likes for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- feed view: new columns are appended at the end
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
  pa.url as author_avatar,
  p.image_ratio,
  (select coalesce(jsonb_object_agg(x.reaction, x.n), '{}'::jsonb)
     from (select l.reaction, count(*)::int as n
             from public.likes l where l.post_id = p.id
            group by l.reaction) x) as reaction_counts,
  (select l.reaction from public.likes l
    where l.post_id = p.id and l.user_id = auth.uid()) as my_reaction
from public.posts p
join public.profiles pr on pr.id = p.author_id
left join public.profile_avatars pa on pa.user_id = pr.id;

grant select on public.posts_feed to authenticated;
