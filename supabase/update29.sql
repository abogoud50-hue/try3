-- update29: reply to a message inside a chat. ASCII only. Safe to run more than once.
-- Adds messages.reply_to (the id of the message being replied to).

alter table public.messages
  add column if not exists reply_to uuid references public.messages(id) on delete set null;

create index if not exists messages_reply_to_idx on public.messages(reply_to);

-- messages already has table-level select/insert grants for authenticated,
-- so the new column needs no extra grant.
