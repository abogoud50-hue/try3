-- update35: timed messages, time capsules, pinned messages. ASCII only. Safe to run more than once.
-- Run update34.sql first.

alter table public.messages add column if not exists expires_at timestamptz;
alter table public.messages add column if not exists deliver_at timestamptz;
alter table public.messages add column if not exists pinned_at timestamptz;

-- Either participant can pin or unpin a message in their conversation.
create or replace function public.pin_message(p_id uuid, p_pin boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  update public.messages
     set pinned_at = case when p_pin then now() else null end
   where id = p_id
     and (sender_id = auth.uid() or receiver_id = auth.uid());
end;
$$;
grant execute on function public.pin_message(uuid, boolean) to authenticated;

-- Removes expired messages. Call from pg_cron if available, e.g.
--   select cron.schedule('purge-messages', '*/10 * * * *', 'select public.purge_expired_messages()');
create or replace function public.purge_expired_messages()
returns void language sql security definer set search_path = public as $$
  delete from public.messages where expires_at is not null and expires_at < now();
$$;
