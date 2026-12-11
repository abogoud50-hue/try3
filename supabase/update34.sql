-- update34: whisper images and voice notes vanish after reading. ASCII only. Safe to run more than once.
-- Run update32.sql first.

create or replace function public.mark_whisper_seen(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.messages
     set whisper_seen_at = now(),
         text = '*',
         media_url = null,
         media_secs = null,
         read_at = coalesce(read_at, now())
   where id = p_id
     and receiver_id = auth.uid()
     and whisper
     and whisper_seen_at is null;
end;
$$;
grant execute on function public.mark_whisper_seen(uuid) to authenticated;
