-- ============================================================================
-- BEYOND 11 — 0008 Server-Side Match Reminders (2 Days & 1 Day Before Match)
-- ============================================================================
-- Tracks dispatched match reminders by (match_id, reminder_kind, scheduled_for_ist)
-- so scheduled reminders never duplicate, automatically invalidate when a
-- match is rescheduled or cancelled, and work when all phones are closed.
-- ============================================================================

create table if not exists public.match_reminder_dispatches (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  reminder_kind text not null check (reminder_kind in ('2_days', '1_day')),
  scheduled_for_ist date not null,
  sent_at timestamptz not null default now(),
  unique (match_id, reminder_kind, scheduled_for_ist)
);

create index if not exists idx_match_reminder_dispatches_match
  on public.match_reminder_dispatches(match_id, scheduled_for_ist);

alter table public.match_reminder_dispatches enable row level security;

drop policy if exists "match_reminder_dispatches_select_auth" on public.match_reminder_dispatches;
create policy "match_reminder_dispatches_select_auth"
  on public.match_reminder_dispatches
  for select
  to authenticated
  using (true);

grant select on public.match_reminder_dispatches to authenticated;
grant all on public.match_reminder_dispatches to service_role;

create or replace function public.invalidate_stale_match_reminders()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status in ('cancelled', 'abandoned', 'completed', 'live') then
    delete from public.match_reminder_dispatches
    where match_id = new.id;
  elsif new.match_date is distinct from old.match_date then
    delete from public.match_reminder_dispatches
    where match_id = new.id
      and scheduled_for_ist <> ((new.match_date at time zone 'Asia/Kolkata')::date);
  end if;
  return new;
end;
$$;

revoke all on function public.invalidate_stale_match_reminders() from public, anon, authenticated;

drop trigger if exists trg_matches_invalidate_stale_reminders on public.matches;
create trigger trg_matches_invalidate_stale_reminders
  after update of match_date, status on public.matches
  for each row execute function public.invalidate_stale_match_reminders();
