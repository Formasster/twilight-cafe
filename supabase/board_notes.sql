-- Corkboard notes for Ame’s Blue Hour.
-- Anyone can read the board and pin a note; nobody can edit or delete from the app
-- (delete unwanted notes in Supabase → Table editor → board_notes).
-- Run once in Supabase → SQL editor.

create table if not exists public.board_notes (
  id bigint generated always as identity primary key,
  created_at timestamptz not null default now(),
  body text not null check (char_length(btrim(body)) between 1 and 140),
  name text not null default 'Guest' check (char_length(name) between 1 and 16),
  color text not null default 'cream' check (color in ('cream', 'pink', 'mint', 'yellow', 'blue'))
);

alter table public.board_notes enable row level security;

drop policy if exists "anyone can read notes" on public.board_notes;
create policy "anyone can read notes" on public.board_notes
  for select to anon, authenticated using (true);

drop policy if exists "anyone can pin a note" on public.board_notes;
create policy "anyone can pin a note" on public.board_notes
  for insert to anon, authenticated with check (true);

-- only body, name and color can be written; id and created_at come from the database
revoke all on public.board_notes from anon, authenticated;
grant select on public.board_notes to anon, authenticated;
grant insert (body, name, color) on public.board_notes to anon, authenticated;

-- flood guard: at most 30 new notes per minute across everyone
create or replace function public.board_notes_rate() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.board_notes where created_at > now() - interval '1 minute') >= 30 then
    raise exception 'board is busy, try again in a minute';
  end if;
  return new;
end $$;

drop trigger if exists board_notes_rate on public.board_notes;
create trigger board_notes_rate before insert on public.board_notes
  for each row execute function public.board_notes_rate();

-- live updates for everyone who has the board open
do $$ begin
  alter publication supabase_realtime add table public.board_notes;
exception when duplicate_object then null;
end $$;
