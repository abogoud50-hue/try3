-- update17 (ASCII only: safe to paste on mobile)
-- reaction intensity: 1 = barely, 2 = a little, 3 = intensely
-- old likes become level 1

alter table public.likes add column if not exists level smallint not null default 1;
alter table public.likes drop constraint if exists likes_level_check;
alter table public.likes add constraint likes_level_check check (level between 1 and 3);

-- feed view: new column my_level is appended at the end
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
    where l.post_id = p.id and l.user_id = auth.uid()) as my_reaction,
  (select l.level from public.likes l
    where l.post_id = p.id and l.user_id = auth.uid()) as my_level
from public.posts p
join public.profiles pr on pr.id = p.author_id
left join public.profile_avatars pa on pa.user_id = pr.id;

grant select on public.posts_feed to authenticated;
