-- update30: edit and delete own chat messages. ASCII only. Safe to run more than once.
-- Run update29.sql first is NOT required, but the chat screen expects both.

alter table public.messages
  add column if not exists edited_at timestamptz;

create or replace function public.edit_message(p_id uuid, p_text text)
returns void language plpgsql security definer set search_path = public as $$
declare t text := btrim(coalesce(p_text, ''));
begin
  if char_length(t) < 1 or char_length(t) > 1000 then
    raise exception 'invalid_text';
  end if;
  update public.messages
     set text = t, edited_at = now()
   where id = p_id and sender_id = auth.uid();
  if not found then
    raise exception 'not_allowed';
  end if;
end;
$$;

create or replace function public.delete_message(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.messages
   where id = p_id and sender_id = auth.uid();
  if not found then
    raise exception 'not_allowed';
  end if;
end;
$$;

grant execute on function public.edit_message(uuid, text) to authenticated;
grant execute on function public.delete_message(uuid) to authenticated;
