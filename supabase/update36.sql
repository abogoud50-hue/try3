-- update36: remove time capsules. ASCII only. Safe to run more than once.
-- Run only after the new app version is installed.
-- Warning: capsules not yet opened become visible to the receiver.
-- To delete them instead, run this line first (while deliver_at exists):
--   delete from public.messages where deliver_at > now();

drop policy if exists "messages hide undelivered" on public.messages;
alter table public.messages drop column if exists deliver_at;
