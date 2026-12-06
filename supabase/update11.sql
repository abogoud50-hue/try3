-- update11 (ASCII only: safe to paste on mobile)
-- story images
alter table public.stories add column if not exists image_url text;
alter table public.stories drop constraint if exists stories_content_check;
alter table public.stories add constraint stories_content_check
  check (char_length(text) > 0 or audio_path is not null or image_url is not null);

-- comment replies
alter table public.comments
  add column if not exists parent_id uuid references public.comments(id) on delete cascade;
create index if not exists comments_parent_idx on public.comments(parent_id);

-- comment like / dislike (value: 1 like, -1 dislike)
create table if not exists public.comment_reactions (
  comment_id uuid not null references public.comments(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  value smallint not null check (value in (1, -1)),
  created_at timestamptz not null default now(),
  primary key (comment_id, user_id)
);
alter table public.comment_reactions enable row level security;

drop policy if exists "comment reactions read" on public.comment_reactions;
create policy "comment reactions read" on public.comment_reactions
  for select to authenticated using (true);
drop policy if exists "comment reactions insert own" on public.comment_reactions;
create policy "comment reactions insert own" on public.comment_reactions
  for insert to authenticated with check (user_id = auth.uid());
drop policy if exists "comment reactions update own" on public.comment_reactions;
create policy "comment reactions update own" on public.comment_reactions
  for update to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());
drop policy if exists "comment reactions delete own" on public.comment_reactions;
create policy "comment reactions delete own" on public.comment_reactions
  for delete to authenticated using (user_id = auth.uid());

grant select, insert, update, delete on public.comment_reactions to authenticated;
