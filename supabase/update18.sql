-- update18 (ASCII only: safe to paste on mobile)
-- comment reactions: five kinds (heart | laugh | wow | sad | angry)
-- old comment likes become hearts

alter table public.comment_reactions add column if not exists reaction text not null default 'heart';
alter table public.comment_reactions drop constraint if exists comment_reactions_reaction_check;
alter table public.comment_reactions add constraint comment_reactions_reaction_check
  check (reaction in ('heart','laugh','wow','sad','angry'));
