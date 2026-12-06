-- update9 (ASCII only: safe to paste on mobile)
create table if not exists public.story_privacy (
  user_id uuid primary key default auth.uid() references public.profiles(id) on delete cascade,
  mode text not null default 'followers'
    check (mode in ('followers','friends','custom')),
  updated_at timestamptz not null default now()
);

create table if not exists public.story_allowed (
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  primary key (owner_id, user_id)
);

create table if not exists public.story_excluded (
  owner_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  primary key (owner_id, user_id)
);

create table if not exists public.story_views (
  story_id uuid not null references public.stories(id) on delete cascade,
  viewer_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  viewed_at timestamptz not null default now(),
  primary key (story_id, viewer_id)
);
create index if not exists story_views_story_idx on public.story_views(story_id);

create table if not exists public.story_reactions (
  story_id uuid not null references public.stories(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  emoji text not null check (char_length(emoji) between 1 and 8),
  created_at timestamptz not null default now(),
  primary key (story_id, user_id)
);
create index if not exists story_reactions_story_idx on public.story_reactions(story_id);

create table if not exists public.story_hidden (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  hidden_user_id uuid not null references public.profiles(id) on delete cascade,
  primary key (user_id, hidden_user_id),
  check (user_id <> hidden_user_id)
);

create or replace function public.can_view_story(p_author uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select p_author = auth.uid()
      or (
        not exists (select 1 from public.story_excluded e
                    where e.owner_id = p_author and e.user_id = auth.uid())
        and case coalesce((select sp.mode from public.story_privacy sp
                           where sp.user_id = p_author), 'followers')
              when 'friends' then public.is_friend(auth.uid(), p_author)
              when 'custom' then exists (select 1 from public.story_allowed a
                                         where a.owner_id = p_author and a.user_id = auth.uid())
              else exists (select 1 from public.follows f
                           where f.follower_id = auth.uid() and f.following_id = p_author)
                   and public.can_view_post(p_author, 'public')
            end
      );
$$;

alter table public.story_privacy enable row level security;
alter table public.story_allowed enable row level security;
alter table public.story_excluded enable row level security;
alter table public.story_views enable row level security;
alter table public.story_reactions enable row level security;
alter table public.story_hidden enable row level security;

drop policy if exists "stories read" on public.stories;
create policy "stories read" on public.stories for select to authenticated
  using (created_at > now() - interval '24 hours' and public.can_view_story(author_id));

drop policy if exists "story privacy own" on public.story_privacy;
create policy "story privacy own" on public.story_privacy for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "story allowed own" on public.story_allowed;
create policy "story allowed own" on public.story_allowed for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists "story excluded own" on public.story_excluded;
create policy "story excluded own" on public.story_excluded for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

drop policy if exists "story hidden own" on public.story_hidden;
create policy "story hidden own" on public.story_hidden for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists "story views read" on public.story_views;
create policy "story views read" on public.story_views for select to authenticated
  using (viewer_id = auth.uid()
         or exists (select 1 from public.stories s
                    where s.id = story_id and s.author_id = auth.uid()));
drop policy if exists "story views insert" on public.story_views;
create policy "story views insert" on public.story_views for insert to authenticated
  with check (viewer_id = auth.uid()
              and exists (select 1 from public.stories s where s.id = story_id));

drop policy if exists "story reactions read" on public.story_reactions;
create policy "story reactions read" on public.story_reactions for select to authenticated
  using (user_id = auth.uid()
         or exists (select 1 from public.stories s
                    where s.id = story_id and s.author_id = auth.uid()));
drop policy if exists "story reactions insert" on public.story_reactions;
create policy "story reactions insert" on public.story_reactions for insert to authenticated
  with check (user_id = auth.uid()
              and exists (select 1 from public.stories s where s.id = story_id));
drop policy if exists "story reactions update" on public.story_reactions;
create policy "story reactions update" on public.story_reactions for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "story reactions delete" on public.story_reactions;
create policy "story reactions delete" on public.story_reactions for delete to authenticated
  using (user_id = auth.uid());

grant select, insert, update, delete on public.story_privacy to authenticated;
grant select, insert, delete on public.story_allowed, public.story_excluded, public.story_hidden to authenticated;
grant select, insert on public.story_views to authenticated;
grant select, insert, update, delete on public.story_reactions to authenticated;

create or replace function public.purge_expired_stories()
returns void language sql security definer set search_path = public as $$
  delete from public.stories where created_at < now() - interval '24 hours';
$$;
grant execute on function public.purge_expired_stories() to authenticated;

do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule('purge-expired-stories', '0 * * * *',
                          'select public.purge_expired_stories()');
  end if;
exception when others then
  null;
end $$;
