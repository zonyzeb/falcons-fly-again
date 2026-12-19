-- 0016_training_attendance.sql
-- Who actually showed up to a training session. Distinct from training_availability
-- (which records intent: available / maybe / unavailable). Admin-written only, so the
-- resulting "training attended" stat is trustworthy. Presence = a row with attended = true.

create table if not exists public.training_attendance (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null references public.training_sessions(id) on delete cascade,
  player_id bigint not null,
  attended boolean not null default true,
  marked_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (session_id, player_id)
);

alter table public.training_attendance enable row level security;

-- Internal data: any signed-in member may read (so players see their own attendance
-- and the stats screen can count it). Only admins may write.
create policy "training_attendance read" on public.training_attendance
  for select to authenticated using (true);
create policy "training_attendance admin write" on public.training_attendance
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

create trigger touch_training_attendance
  before update on public.training_attendance
  for each row execute function public.touch_updated_at();

create index if not exists training_attendance_session_idx on public.training_attendance (session_id);
create index if not exists training_attendance_player_idx on public.training_attendance (player_id);
