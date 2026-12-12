-- Training scheduling polls. An admin proposes several candidate day/time slots,
-- signed-in members vote (multi-select — tick every slot they can make), and an
-- admin confirms one slot. Confirming turns the slot into a real training_session
-- (0013_training.sql) and auto-marks that slot's voters 'available'. Internal only
-- (signed-in members read; the public site does not), same model as training.

-- ─────────────────────────────────────────────────────────────
-- training_polls: one scheduling poll with several candidate slots.
-- ─────────────────────────────────────────────────────────────
create table public.training_polls (
  id                 uuid primary key default gen_random_uuid(),
  title              text not null,          -- the question / session label, e.g. "Nets next week"
  notes              text,
  status             text not null default 'open' check (status in ('open', 'closed')),
  created_by         uuid references auth.users (id) on delete set null,
  chosen_option_id   uuid,                   -- set on confirm (FK added once options exist)
  created_session_id uuid references public.training_sessions (id) on delete set null,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now()
);

alter table public.training_polls enable row level security;

-- Internal only — signed-in members/admins can read.
create policy "training_polls: read (signed in)"
  on public.training_polls for select
  to authenticated
  using (true);

-- Only admins create / edit / close / delete polls.
create policy "training_polls: admin write"
  on public.training_polls for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

create trigger training_polls_touch
  before update on public.training_polls
  for each row execute function public.touch_updated_at();

-- ─────────────────────────────────────────────────────────────
-- training_poll_options: a candidate day/time slot within a poll.
-- ─────────────────────────────────────────────────────────────
create table public.training_poll_options (
  id           uuid primary key default gen_random_uuid(),
  poll_id      uuid not null references public.training_polls (id) on delete cascade,
  option_date  date not null,
  start_time   time,
  end_time     time,
  location     text,
  sort_order   integer not null default 0,
  created_at   timestamptz not null default now()
);

create index training_poll_options_poll_id_idx on public.training_poll_options (poll_id);

alter table public.training_poll_options enable row level security;

create policy "training_poll_options: read (signed in)"
  on public.training_poll_options for select
  to authenticated
  using (true);

create policy "training_poll_options: admin write"
  on public.training_poll_options for all
  to authenticated
  using (public.is_admin())
  with check (public.is_admin());

-- Now that options exist, point a poll's chosen slot at one of them.
alter table public.training_polls
  add constraint training_polls_chosen_option_fkey
  foreign key (chosen_option_id) references public.training_poll_options (id) on delete set null;

-- ─────────────────────────────────────────────────────────────
-- training_poll_votes: one row per (option, player) vote. Multi-select, so a
-- player may hold several rows in one poll. Names are visible to all signed-in
-- members. Keyed by player_id (like training_availability) so admins can manage
-- votes for unlinked players too.
-- ─────────────────────────────────────────────────────────────
create table public.training_poll_votes (
  id          uuid primary key default gen_random_uuid(),
  poll_id     uuid not null references public.training_polls (id) on delete cascade,
  option_id   uuid not null references public.training_poll_options (id) on delete cascade,
  player_id   bigint not null,
  set_by      uuid references auth.users (id) on delete set null,
  created_at  timestamptz not null default now(),
  unique (option_id, player_id)
);

create index training_poll_votes_poll_id_idx on public.training_poll_votes (poll_id);

alter table public.training_poll_votes enable row level security;

-- Internal only — signed-in members/admins can read every vote (names visible).
create policy "training_poll_votes: read (signed in)"
  on public.training_poll_votes for select
  to authenticated
  using (true);

-- A member votes for their own linked player; admins may manage any vote.
create policy "training_poll_votes: member or admin insert"
  on public.training_poll_votes for insert
  to authenticated
  with check (
    public.is_admin()
    or player_id = (select player_id from public.profiles where id = auth.uid())
  );

-- Changing a vote is delete + insert; deletes are gated the same way.
create policy "training_poll_votes: member or admin delete"
  on public.training_poll_votes for delete
  to authenticated
  using (
    public.is_admin()
    or player_id = (select player_id from public.profiles where id = auth.uid())
  );
