-- update10 (ASCII only: safe to paste on mobile)
alter table public.stories add column if not exists audio_path text;
alter table public.stories add column if not exists audio_seconds int;

do $$
declare c record;
begin
  for c in
    select conname from pg_constraint
    where conrelid = 'public.stories'::regclass
      and contype = 'c'
      and pg_get_constraintdef(oid) ilike '%char_length%'
  loop
    execute format('alter table public.stories drop constraint %I', c.conname);
  end loop;
end $$;

alter table public.stories alter column text set default '';
alter table public.stories drop constraint if exists stories_text_len_check;
alter table public.stories add constraint stories_text_len_check
  check (char_length(text) <= 200);
alter table public.stories drop constraint if exists stories_content_check;
alter table public.stories add constraint stories_content_check
  check (char_length(text) > 0 or audio_path is not null);
alter table public.stories drop constraint if exists stories_audio_seconds_check;
alter table public.stories add constraint stories_audio_seconds_check
  check (audio_seconds is null or audio_seconds between 1 and 30);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('story-audio', 'story-audio', false, 5242880,
        array['audio/mp4','audio/aac','audio/x-m4a','audio/m4a','audio/mpeg',
              'audio/webm','video/webm','audio/ogg','audio/wav','audio/x-wav'])
on conflict (id) do update
  set public = false,
      file_size_limit = 5242880,
      allowed_mime_types = array['audio/mp4','audio/aac','audio/x-m4a','audio/m4a','audio/mpeg',
                                 'audio/webm','video/webm','audio/ogg','audio/wav','audio/x-wav'];

drop policy if exists "story audio read" on storage.objects;
create policy "story audio read" on storage.objects for select to authenticated
  using (bucket_id = 'story-audio'
         and ((storage.foldername(name))[1] = auth.uid()::text
              or exists (select 1 from public.stories s
                         where s.audio_path = name
                           and public.can_view_story(s.author_id))));

drop policy if exists "story audio insert own" on storage.objects;
create policy "story audio insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'story-audio'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "story audio delete own" on storage.objects;
create policy "story audio delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'story-audio'
         and (storage.foldername(name))[1] = auth.uid()::text);

alter table public.notifications
  add column if not exists story_id uuid references public.stories(id) on delete cascade;

alter table public.notifications drop constraint if exists notifications_type_check;
alter table public.notifications add constraint notifications_type_check
  check (type in ('like','comment','follow','mention','message',
                  'friend_request','friend_accept','story_reaction'));

create or replace function public.notify_on_story_reaction()
returns trigger language plpgsql security definer set search_path = public as $$
declare owner uuid;
begin
  select author_id into owner from public.stories where id = new.story_id;
  if owner is null or owner = new.user_id then
    return new;
  end if;
  delete from public.notifications
   where user_id = owner and actor_id = new.user_id
     and story_id = new.story_id and type = 'story_reaction';
  insert into public.notifications (user_id, actor_id, type, story_id, body)
  values (owner, new.user_id, 'story_reaction', new.story_id, new.emoji);
  return new;
end;
$$;

drop trigger if exists on_story_reaction on public.story_reactions;
create trigger on_story_reaction
after insert or update of emoji on public.story_reactions
for each row execute function public.notify_on_story_reaction();
