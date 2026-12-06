-- update14 (ASCII only: safe to paste on mobile)
-- story text position / size and background color
alter table public.stories add column if not exists text_dx double precision;
alter table public.stories add column if not exists text_dy double precision;
alter table public.stories add column if not exists text_scale double precision;
alter table public.stories add column if not exists bg_color bigint;
