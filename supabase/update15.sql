-- update15 (ASCII only: safe to paste on mobile)
-- story text font and text color
alter table public.stories add column if not exists text_font text;
alter table public.stories add column if not exists text_color bigint;
