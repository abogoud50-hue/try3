-- update16 (ASCII only: safe to paste on mobile)
-- story image position / size (manual control)
alter table public.stories add column if not exists img_dx double precision;
alter table public.stories add column if not exists img_dy double precision;
alter table public.stories add column if not exists img_scale double precision;
