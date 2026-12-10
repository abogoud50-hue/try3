-- update31: image and voice messages in chats. ASCII only. Safe to run more than once.

alter table public.messages add column if not exists media_url text;
alter table public.messages add column if not exists media_type text;
alter table public.messages add column if not exists media_secs integer;

-- allow an empty text when the message carries media
do $$
declare c text;
begin
  for c in
    select conname from pg_constraint
     where conrelid = 'public.messages'::regclass
       and contype = 'c'
       and pg_get_constraintdef(oid) ilike '%char_length(text)%'
  loop
    execute format('alter table public.messages drop constraint %I', c);
  end loop;
end $$;

alter table public.messages
  add constraint messages_content_check
  check (char_length(text) <= 1000
         and (char_length(text) >= 1 or media_url is not null));

-- storage bucket for chat media (images and voice notes)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('chat-media', 'chat-media', true, 10485760,
        array['image/jpeg','image/png','image/webp','image/gif',
              'audio/mp4','audio/aac','audio/m4a','audio/x-m4a','audio/mpeg',
              'audio/ogg','audio/webm','audio/wav'])
on conflict (id) do update
  set public = true,
      file_size_limit = 10485760,
      allowed_mime_types = array['image/jpeg','image/png','image/webp','image/gif',
              'audio/mp4','audio/aac','audio/m4a','audio/x-m4a','audio/mpeg',
              'audio/ogg','audio/webm','audio/wav'];

drop policy if exists "chat media read" on storage.objects;
create policy "chat media read" on storage.objects for select
  using (bucket_id = 'chat-media');

drop policy if exists "chat media insert own" on storage.objects;
create policy "chat media insert own" on storage.objects for insert to authenticated
  with check (bucket_id = 'chat-media'
              and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "chat media delete own" on storage.objects;
create policy "chat media delete own" on storage.objects for delete to authenticated
  using (bucket_id = 'chat-media'
         and (storage.foldername(name))[1] = auth.uid()::text);
