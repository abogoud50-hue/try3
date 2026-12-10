-- update28: posts inside groups (post, discussion, poll). ASCII only. Safe to run more than once.
-- Requires update25_full.sql.

create table if not exists public.group_posts (
  id uuid primary key default gen_random_uuid(),
  group_id uuid not null references public.community_groups(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind text not null default 'post' check (kind in ('post','discussion','poll')),
  title text not null default '' check (char_length(title) <= 150),
  body text not null default '' check (char_length(body) <= 3000),
  options text[] not null default '{}',
  created_at timestamptz not null default now(),
  check (case kind
    when 'post' then char_length(btrim(body)) > 0
    when 'discussion' then char_length(btrim(title)) > 0
    else char_length(btrim(title)) > 0 and cardinality(options) between 2 and 6
  end)
);
create index if not exists group_posts_group_idx on public.group_posts(group_id, created_at desc);

create table if not exists public.group_post_replies (
  id uuid primary key default gen_random_uuid(),
  post_id uuid not null references public.group_posts(id) on delete cascade,
  author_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 1000),
  created_at timestamptz not null default now()
);
create index if not exists group_post_replies_post_idx on public.group_post_replies(post_id, created_at);

create table if not exists public.group_poll_votes (
  post_id uuid not null references public.group_posts(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  option_index int not null check (option_index >= 0),
  primary key (post_id, user_id)
);

create or replace function public.can_read_group(p_group uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from community_groups g where g.id = p_group and (g.privacy = 'public'
    or exists (select 1 from group_members m where m.group_id = g.id and m.user_id = auth.uid() and m.status = 'member')));
$$;

create or replace function public.is_group_member(p_group uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from group_members where group_id = p_group and user_id = auth.uid() and status = 'member');
$$;

alter table public.group_posts enable row level security;
alter table public.group_post_replies enable row level security;
alter table public.group_poll_votes enable row level security;

drop policy if exists gp_select on public.group_posts;
create policy gp_select on public.group_posts for select to authenticated
  using (public.can_read_group(group_id) and not public.is_blocked_pair(auth.uid(), author_id));
drop policy if exists gp_insert on public.group_posts;
create policy gp_insert on public.group_posts for insert to authenticated
  with check (author_id = auth.uid() and public.is_group_member(group_id));
drop policy if exists gp_delete on public.group_posts;
create policy gp_delete on public.group_posts for delete to authenticated
  using (author_id = auth.uid() or public.is_group_owner(group_id));

-- The subquery on group_posts applies gp_select, so replies follow the post's visibility.
drop policy if exists gpr_select on public.group_post_replies;
create policy gpr_select on public.group_post_replies for select to authenticated
  using (exists (select 1 from group_posts p where p.id = post_id)
    and not public.is_blocked_pair(auth.uid(), author_id));
drop policy if exists gpr_insert on public.group_post_replies;
create policy gpr_insert on public.group_post_replies for insert to authenticated
  with check (author_id = auth.uid()
    and exists (select 1 from group_posts p where p.id = post_id and public.is_group_member(p.group_id)));

-- Votes are only read/written through the functions below.

create or replace function public.vote_group_poll(p_post uuid, p_option int)
returns void language plpgsql security definer set search_path = public as $$
declare p group_posts;
begin
  select * into p from group_posts where id = p_post and kind = 'poll';
  if not found or not is_group_member(p.group_id) then raise exception 'forbidden'; end if;
  if p_option < 0 or p_option >= cardinality(p.options) then raise exception 'invalid_option'; end if;
  insert into group_poll_votes(post_id, user_id, option_index) values (p_post, auth.uid(), p_option)
  on conflict (post_id, user_id) do update set option_index = excluded.option_index;
end $$;

create or replace function public.list_group_posts(p_group uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when auth.uid() is null then '[]'::jsonb else
    coalesce(jsonb_agg(x.item order by x.created_at desc), '[]'::jsonb) end from (
    select p.created_at, jsonb_build_object(
      'id', p.id, 'kind', p.kind, 'title', p.title, 'body', p.body,
      'options', to_jsonb(p.options), 'created_at', p.created_at,
      'author', jsonb_build_object('id', a.id, 'name', a.name, 'handle', a.handle, 'color_value', a.color_value,
        'avatar_url', case when can_view_media(a.id, 'avatar')
        then (select v.url from profile_avatars v where v.user_id = a.id) end),
      'replies', (select count(*) from group_post_replies r where r.post_id = p.id
        and not is_blocked_pair(auth.uid(), r.author_id)),
      'votes', (select jsonb_agg((select count(*) from group_poll_votes v where v.post_id = p.id and v.option_index = i - 1) order by i)
        from generate_series(1, cardinality(p.options)) i),
      'my_vote', (select v.option_index from group_poll_votes v where v.post_id = p.id and v.user_id = auth.uid())
    ) as item
    from group_posts p join profiles a on a.id = p.author_id
    where p.group_id = p_group and can_read_group(p_group) and not is_blocked_pair(auth.uid(), p.author_id)
    order by p.created_at desc
    limit 100
  ) x;
$$;

grant select, insert, delete on public.group_posts to authenticated;
grant select, insert on public.group_post_replies to authenticated;
revoke all on function public.list_group_posts(uuid) from public;
revoke all on function public.vote_group_poll(uuid, int) from public;
grant execute on function public.can_read_group(uuid), public.is_group_member(uuid),
  public.vote_group_poll(uuid, int), public.list_group_posts(uuid) to authenticated;
