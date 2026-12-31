-- ============================================================================
-- BEYOND 11 — 0008 Server-Side Match Reminders (2 Days & 1 Day Before Match)
-- ============================================================================
-- Tracks dispatched match reminders with an atomic lease-based state machine
-- and a per-device push_delivery_attempts ledger so:
--   1. Concurrent cron invocations never process the same reminder twice.
--   2. Failed FCM deliveries remain retryable per device without re-sending
--      to devices that already succeeded.
--   3. Crashed invocations recover automatically after the lease expires.
--   4. Rescheduling or cancelling a match invalidates stale reminders.
-- ============================================================================

create table if not exists public.match_reminder_dispatches (
  id uuid primary key default gen_random_uuid(),
  match_id uuid not null references public.matches(id) on delete cascade,
  reminder_kind text not null check (reminder_kind in ('2_days', '1_day')),
  scheduled_for_ist date not null,
  status text not null default 'processing'
    check (status in ('processing', 'sent', 'failed')),
  claimed_at timestamptz not null default now(),
  in_app_sent boolean not null default false,
  sent_at timestamptz not null default now(),
  unique (match_id, reminder_kind, scheduled_for_ist)
);

alter table public.match_reminder_dispatches
  add column if not exists status text not null default 'sent',
  add column if not exists claimed_at timestamptz not null default now(),
  add column if not exists in_app_sent boolean not null default true;

alter table public.match_reminder_dispatches
  alter column status set default 'processing',
  alter column in_app_sent set default false;

do $$
begin
  if not exists (
    select 1
    from pg_constraint
    where conname = 'match_reminder_dispatches_status_check'
      and conrelid = 'public.match_reminder_dispatches'::regclass
  ) then
    alter table public.match_reminder_dispatches
      add constraint match_reminder_dispatches_status_check
      check (status in ('processing', 'sent', 'failed'));
  end if;
end $$;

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

create or replace function public.claim_match_reminder_dispatch(
  p_match_id uuid,
  p_reminder_kind text,
  p_scheduled_for_ist date,
  p_lease_seconds integer default 300
)
returns table (
  id uuid,
  in_app_sent boolean
)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_match_id is null or p_scheduled_for_ist is null then
    raise exception 'match_id and scheduled_for_ist are required';
  end if;

  if p_reminder_kind not in ('2_days', '1_day') then
    raise exception 'Invalid reminder_kind';
  end if;

  if p_lease_seconds is null or p_lease_seconds < 30 then
    p_lease_seconds := 300;
  end if;

  return query
  insert into public.match_reminder_dispatches as d (
    match_id,
    reminder_kind,
    scheduled_for_ist,
    status,
    claimed_at
  )
  values (
    p_match_id,
    p_reminder_kind,
    p_scheduled_for_ist,
    'processing',
    now()
  )
  on conflict (match_id, reminder_kind, scheduled_for_ist) do update
    set status = 'processing',
        claimed_at = now()
    where d.status = 'failed'
       or (
         d.status = 'processing'
         and d.claimed_at < now() - pg_catalog.make_interval(secs => p_lease_seconds)
       )
  returning d.id, d.in_app_sent;
end;
$$;

revoke all on function public.claim_match_reminder_dispatch(uuid, text, date, integer)
  from public, anon, authenticated;
grant execute on function public.claim_match_reminder_dispatch(uuid, text, date, integer)
  to service_role;

-- Per-device FCM delivery ledger for idempotent retries.
create table if not exists public.push_delivery_attempts (
  idempotency_key text not null,
  device_token_id uuid not null references public.device_push_tokens(id) on delete cascade,
  status text not null default 'sending'
    check (status in ('sending', 'sent', 'failed', 'unregistered')),
  claimed_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (idempotency_key, device_token_id)
);

create index if not exists idx_push_delivery_attempts_status
  on public.push_delivery_attempts(status, claimed_at);

alter table public.push_delivery_attempts enable row level security;

revoke all on public.push_delivery_attempts from public, anon, authenticated;
grant all on public.push_delivery_attempts to service_role;

create or replace function public.claim_push_delivery_attempt(
  p_idempotency_key text,
  p_device_token_id uuid,
  p_lease_seconds integer default 300
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_claimed_key text;
begin
  if p_idempotency_key is null
     or pg_catalog.btrim(p_idempotency_key) = ''
     or p_device_token_id is null then
    return false;
  end if;

  if p_lease_seconds is null or p_lease_seconds < 30 then
    p_lease_seconds := 300;
  end if;

  insert into public.push_delivery_attempts as a (
    idempotency_key,
    device_token_id,
    status,
    claimed_at,
    updated_at
  )
  values (
    pg_catalog.btrim(p_idempotency_key),
    p_device_token_id,
    'sending',
    now(),
    now()
  )
  on conflict (idempotency_key, device_token_id) do update
    set status = 'sending',
        claimed_at = now(),
        updated_at = now()
    where a.status = 'failed'
       or (
         a.status = 'sending'
         and a.claimed_at < now() - pg_catalog.make_interval(secs => p_lease_seconds)
       )
  returning a.idempotency_key into v_claimed_key;

  return v_claimed_key is not null;
end;
$$;

revoke all on function public.claim_push_delivery_attempt(text, uuid, integer)
  from public, anon, authenticated;
grant execute on function public.claim_push_delivery_attempt(text, uuid, integer)
  to service_role;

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

revoke all on function public.invalidate_stale_match_reminders()
  from public, anon, authenticated;

drop trigger if exists trg_matches_invalidate_stale_reminders on public.matches;
create trigger trg_matches_invalidate_stale_reminders
  after update of match_date, status on public.matches
  for each row execute function public.invalidate_stale_match_reminders();
