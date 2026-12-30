-- ============================================================================
-- BEYOND 11 – Phase 1 Supabase PostgreSQL Schema, Triggers, RLS & RPCs
-- Targeted Security & Data-Integrity Revision
-- Review-only migration: do NOT execute until approved.
-- ============================================================================

create extension if not exists "pgcrypto";

-- ----------------------------------------------------------------------------
-- 0. SHARED TRIGGER FUNCTIONS
-- ----------------------------------------------------------------------------

create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create or replace function public.normalize_email_fields()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  if tg_table_name = 'users' then
    new.email := lower(trim(new.email));
  elsif tg_table_name = 'players' then
    new.authorized_email := lower(trim(new.authorized_email));
  end if;
  return new;
end;
$$;

-- ----------------------------------------------------------------------------
-- 1. CORE IDENTITY & SQUAD TABLES
-- ----------------------------------------------------------------------------

create table if not exists public.users (
  id uuid primary key references auth.users(id) on delete cascade,
  email text not null,
  display_name text not null,
  role text not null default 'player' check (role in ('super_admin', 'player')),
  jersey_number integer,
  is_active boolean not null default true,
  photo_url text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists idx_users_email_lower_unique
  on public.users (lower(trim(email)));

drop trigger if exists trg_users_normalize_email on public.users;
create trigger trg_users_normalize_email
  before insert or update of email on public.users
  for each row execute function public.normalize_email_fields();

drop trigger if exists trg_users_updated_at on public.users;
create trigger trg_users_updated_at
  before update on public.users
  for each row execute function public.set_updated_at();

create table if not exists public.players (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique references public.users(id) on delete set null,
  authorized_email text not null,
  full_name text not null,
  jersey_name text not null,
  jersey_number integer not null unique check (jersey_number >= 0 and jersey_number <= 999),
  date_of_birth text,
  primary_role text not null default 'All-Rounder',
  batting_style text not null default 'Right Handed',
  bowling_style text not null default 'Right-arm Medium',
  batting_position text not null default 'Middle Order',
  inspiration text,
  photo_url text,
  is_active boolean not null default true,

  -- Aggregated career stats (default 0; recalculated from completed matches only).
  -- Note: total_matches reflects matches with recorded delivery participation
  -- (striker, non-striker, dismissed batter, bowler, or fielder) until a
  -- separate playing-XI participation table is introduced.
  total_matches integer not null default 0 check (total_matches >= 0),
  total_runs integer not null default 0 check (total_runs >= 0),
  highest_score integer not null default 0 check (highest_score >= 0),
  batting_average numeric(6,2) not null default 0.00 check (batting_average >= 0),
  strike_rate numeric(6,2) not null default 0.00 check (strike_rate >= 0),
  total_wickets integer not null default 0 check (total_wickets >= 0),
  bowling_average numeric(6,2) not null default 0.00 check (bowling_average >= 0),
  economy_rate numeric(6,2) not null default 0.00 check (economy_rate >= 0),
  best_bowling text not null default '-',
  total_catches integer not null default 0 check (total_catches >= 0),

  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create unique index if not exists idx_players_authorized_email_unique
  on public.players (lower(trim(authorized_email)));

drop trigger if exists trg_players_normalize_email on public.players;
create trigger trg_players_normalize_email
  before insert or update of authorized_email on public.players
  for each row execute function public.normalize_email_fields();

drop trigger if exists trg_players_updated_at on public.players;
create trigger trg_players_updated_at
  before update on public.players
  for each row execute function public.set_updated_at();

-- Keep users.is_active synchronized when Admin disables/enables a player.
create or replace function public.sync_player_active_to_user()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if new.user_id is not null and new.is_active is distinct from old.is_active then
    update public.users
    set is_active = new.is_active,
        updated_at = now()
    where id = new.user_id;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_players_sync_active on public.players;
create trigger trg_players_sync_active
  after update of is_active on public.players
  for each row execute function public.sync_player_active_to_user();

create table if not exists public.player_private_contacts (
  player_id uuid primary key references public.players(id) on delete cascade,
  email text,
  phone text,
  emergency_contact text,
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_private_contacts_updated_at on public.player_private_contacts;
create trigger trg_private_contacts_updated_at
  before update on public.player_private_contacts
  for each row execute function public.set_updated_at();

create table if not exists public.profile_edit_requests (
  id uuid primary key default gen_random_uuid(),
  player_id uuid not null references public.players(id) on delete cascade,
  requested_by_user_id uuid not null references public.users(id) on delete cascade,
  player_name text not null,
  player_photo_url text,
  previous_values jsonb not null,
  changes jsonb not null,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  submitted_at timestamptz not null default now(),
  reviewed_by uuid references public.users(id),
  reviewed_at timestamptz,
  rejection_reason text
);

create table if not exists public.audit_logs (
  id uuid primary key default gen_random_uuid(),
  action text not null,
  actor_uid uuid references public.users(id),
  target_player_id uuid references public.players(id) on delete set null,
  target_uid uuid,
  request_id uuid references public.profile_edit_requests(id) on delete set null,
  previous_values jsonb,
  new_values jsonb,
  rejection_reason text,
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 2. MATCHES, SCORING & PERFORMANCE CARDS
-- ----------------------------------------------------------------------------

create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  opponent text not null,
  venue text not null,
  match_date timestamptz not null,
  format text not null check (format in ('overs10', 'overs15', 'overs20', 'overs25', 'custom')),
  overs integer not null check (overs between 1 and 100),
  status text not null default 'upcoming' check (status in ('upcoming', 'live', 'completed', 'cancelled')),
  toss_winner text,
  toss_decision text,
  result_summary text,
  winner_team text,
  margin text,
  player_of_the_match_id uuid references public.players(id) on delete set null,
  player_of_the_match_name text,
  created_by uuid references public.users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_matches_updated_at on public.matches;
create trigger trg_matches_updated_at
  before update on public.matches
  for each row execute function public.set_updated_at();

create table if not exists public.innings (
  id text primary key,
  match_id uuid not null references public.matches(id) on delete cascade,
  innings_number integer not null check (innings_number in (1, 2)),
  batting_team_name text not null,
  bowling_team_name text not null,
  max_overs integer not null check (max_overs between 1 and 100),
  target integer check (target is null or target > 0),
  is_declared boolean not null default false,
  updated_at timestamptz not null default now(),
  unique (match_id, innings_number)
);

drop trigger if exists trg_innings_updated_at on public.innings;
create trigger trg_innings_updated_at
  before update on public.innings
  for each row execute function public.set_updated_at();

-- Deliveries table:
-- striker_id, non_striker_id, bowler_id, and dismissed_batter_id are TEXT so they
-- support both BEYOND 11 player UUIDs (players.id::text) and opposition players
-- (e.g. 'ext_<slug>'). fielder_id references public.players(id) when a BEYOND 11
-- fielder is selected.
create table if not exists public.deliveries (
  id text primary key,
  match_id uuid not null,
  innings_number integer not null check (innings_number in (1, 2)),
  sequence_number integer not null check (sequence_number > 0),
  striker_id text not null,
  striker_name text not null,
  non_striker_id text not null,
  non_striker_name text not null,
  bowler_id text not null,
  bowler_name text not null,
  runs_off_bat integer not null default 0 check (runs_off_bat between 0 and 6),
  extra_type text not null default 'none' check (extra_type in ('none', 'wide', 'noBall', 'bye', 'legBye')),
  extra_runs integer not null default 0 check (extra_runs between 0 and 20),
  is_wicket boolean not null default false,
  dismissal_type text check (
    dismissal_type is null or dismissal_type in (
      'bowled', 'caught', 'lbw', 'runOut', 'stumped',
      'hitWicket', 'retiredOut', 'retiredHurt', 'other'
    )
  ),
  dismissed_batter_id text,
  dismissed_batter_name text,
  fielder_id uuid references public.players(id) on delete set null,
  fielder_name text,
  created_at timestamptz not null default now(),
  constraint fk_deliveries_innings
    foreign key (match_id, innings_number)
    references public.innings(match_id, innings_number)
    on delete cascade,
  constraint chk_deliveries_wicket_type
    check (not is_wicket or dismissal_type is not null),
  unique (match_id, innings_number, sequence_number)
);

create table if not exists public.performance_cards (
  id text primary key,
  match_id uuid not null references public.matches(id) on delete cascade,
  player_id uuid not null references public.players(id) on delete cascade,
  card_type text not null check (
    card_type in (
      'playerOfTheMatch', 'bestBatter', 'bestBowler',
      'mostEconomical', 'bestAllRounder', 'individual'
    )
  ),
  stats_snapshot jsonb not null,
  image_url text,
  created_at timestamptz not null default now(),
  unique (match_id, player_id, card_type)
);

-- ----------------------------------------------------------------------------
-- 3. ANNOUNCEMENTS, NOTIFICATIONS & GALLERY
-- ----------------------------------------------------------------------------

create table if not exists public.announcements (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  description text not null,
  category text not null check (
    category in ('matchDay', 'practice', 'tournament', 'meeting', 'importantUpdate', 'general')
  ),
  announcement_date timestamptz not null,
  published_at timestamptz not null default now(),
  expiry_date timestamptz,
  image_url text,
  match_id uuid references public.matches(id) on delete set null,
  published_by uuid not null references public.users(id),
  published_by_name text not null default 'AK',
  send_push_notification boolean not null default true,
  push_sent boolean not null default false,
  updated_at timestamptz not null default now()
);

drop trigger if exists trg_announcements_updated_at on public.announcements;
create trigger trg_announcements_updated_at
  before update on public.announcements
  for each row execute function public.set_updated_at();

create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  recipient_user_id uuid not null references public.users(id) on delete cascade,
  title text not null,
  body text not null,
  type text not null,
  reference_id text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.gallery_items (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  caption text,
  media_type text not null default 'photo' check (media_type in ('photo', 'highlight')),
  media_url text not null,
  thumbnail_url text,
  match_id uuid references public.matches(id) on delete set null,
  uploaded_by uuid not null references public.users(id),
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 4. INDEXES
-- ----------------------------------------------------------------------------

create index if not exists idx_players_jersey on public.players(jersey_number);
create index if not exists idx_edit_requests_player on public.profile_edit_requests(player_id, submitted_at desc);
create index if not exists idx_edit_requests_status on public.profile_edit_requests(status, submitted_at desc);
create index if not exists idx_matches_status_date on public.matches(status, match_date);
create index if not exists idx_deliveries_match_seq on public.deliveries(match_id, innings_number, sequence_number);
create index if not exists idx_announcements_published on public.announcements(published_at desc);
create index if not exists idx_notifications_recipient on public.notifications(recipient_user_id, created_at desc);
create index if not exists idx_gallery_match on public.gallery_items(match_id, created_at desc);

-- ----------------------------------------------------------------------------
-- 5. SECURITY HELPER FUNCTIONS (ZERO CLIENT TRUST)
-- ----------------------------------------------------------------------------

create or replace function public.is_super_admin()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select coalesce(
    (auth.jwt() -> 'app_metadata' ->> 'role') = 'super_admin',
    false
  );
$$;

-- Requires BOTH users.is_active = true AND linked players.is_active = true
-- (unless the caller is Super Admin AK).
create or replace function public.is_authorized_team_member()
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $$
  select public.is_super_admin()
    or exists (
      select 1
      from public.users u
      join public.players p on p.user_id = u.id
      where u.id = auth.uid()
        and u.is_active = true
        and p.is_active = true
    );
$$;

-- Guard trigger: non-admin users may only update notifications.is_read
-- and cannot change id, recipient_user_id, title, body, type, reference_id, or created_at.
create or replace function public.guard_notification_update()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    if new.id is distinct from old.id
       or new.recipient_user_id is distinct from old.recipient_user_id
       or new.title is distinct from old.title
       or new.body is distinct from old.body
       or new.type is distinct from old.type
       or new.reference_id is distinct from old.reference_id
       or new.created_at is distinct from old.created_at then
      raise exception 'Players may only mark notifications as read.';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_notifications_guard_update on public.notifications;
create trigger trg_notifications_guard_update
  before update on public.notifications
  for each row execute function public.guard_notification_update();

-- Server-authoritative snapshot for profile_edit_requests:
-- Ignores any client-supplied player_name, player_photo_url, or previous_values
-- and populates them directly from public.players & public.player_private_contacts.
create or replace function public.populate_profile_edit_request_snapshot()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_player record;
  v_contact record;
  v_current_map jsonb;
  v_prev jsonb := '{}'::jsonb;
  v_key text;
begin
  select * into v_player from public.players where id = new.player_id;
  if not found then
    raise exception 'Player not found.';
  end if;

  select * into v_contact from public.player_private_contacts where player_id = new.player_id;

  v_current_map := jsonb_build_object(
    'fullName', v_player.full_name,
    'jerseyName', v_player.jersey_name,
    'jerseyNumber', v_player.jersey_number,
    'dateOfBirth', v_player.date_of_birth,
    'battingStyle', v_player.batting_style,
    'bowlingStyle', v_player.bowling_style,
    'primaryRole', v_player.primary_role,
    'battingPosition', v_player.batting_position,
    'inspiration', v_player.inspiration,
    'photoUrl', v_player.photo_url,
    'phone', v_contact.phone,
    'emergencyContact', v_contact.emergency_contact
  );

  for v_key in select jsonb_object_keys(coalesce(new.changes, '{}'::jsonb)) loop
    if v_current_map ? v_key then
      v_prev := v_prev || jsonb_build_object(v_key, v_current_map -> v_key);
    end if;
  end loop;

  new.player_name := v_player.full_name;
  new.player_photo_url := v_player.photo_url;
  new.previous_values := v_prev;
  new.status := 'pending';
  new.reviewed_by := null;
  new.reviewed_at := null;
  new.rejection_reason := null;
  return new;
end;
$$;

drop trigger if exists trg_profile_edit_requests_snapshot on public.profile_edit_requests;
create trigger trg_profile_edit_requests_snapshot
  before insert on public.profile_edit_requests
  for each row execute function public.populate_profile_edit_request_snapshot();

-- ----------------------------------------------------------------------------
-- 6. ROW LEVEL SECURITY POLICIES
-- ----------------------------------------------------------------------------

alter table public.users enable row level security;
alter table public.players enable row level security;
alter table public.player_private_contacts enable row level security;
alter table public.profile_edit_requests enable row level security;
alter table public.audit_logs enable row level security;
alter table public.matches enable row level security;
alter table public.innings enable row level security;
alter table public.deliveries enable row level security;
alter table public.performance_cards enable row level security;
alter table public.announcements enable row level security;
alter table public.notifications enable row level security;
alter table public.gallery_items enable row level security;

-- users
create policy "users_select_own_or_admin" on public.users
  for select using (public.is_super_admin() or id = auth.uid());
create policy "users_admin_write" on public.users
  for all using (public.is_super_admin()) with check (public.is_super_admin());

-- players
create policy "players_select_team" on public.players
  for select using (public.is_authorized_team_member());
create policy "players_admin_write" on public.players
  for all using (public.is_super_admin()) with check (public.is_super_admin());

-- player_private_contacts
create policy "private_contacts_select_owner_or_admin" on public.player_private_contacts
  for select using (
    public.is_super_admin()
    or (
      public.is_authorized_team_member()
      and exists (
        select 1 from public.players p
        where p.id = player_id and p.user_id = auth.uid()
      )
    )
  );
create policy "private_contacts_admin_write" on public.player_private_contacts
  for all using (public.is_super_admin()) with check (public.is_super_admin());

-- profile_edit_requests (direct UPDATE/DELETE omitted; must go through review_profile_edit_request RPC)
create policy "edit_requests_select_owner_or_admin" on public.profile_edit_requests
  for select using (
    public.is_super_admin()
    or (public.is_authorized_team_member() and requested_by_user_id = auth.uid())
  );
create policy "edit_requests_player_insert" on public.profile_edit_requests
  for insert with check (
    public.is_authorized_team_member()
    and requested_by_user_id = auth.uid()
    and status = 'pending'
    and reviewed_by is null
    and reviewed_at is null
    and exists (
      select 1 from public.players p
      where p.id = player_id and p.user_id = auth.uid()
    )
  );

-- audit_logs (read-only for Super Admin; written only via SECURITY DEFINER RPCs)
create policy "audit_logs_admin_select" on public.audit_logs
  for select using (public.is_super_admin());

-- matches, innings, deliveries, performance_cards, announcements, gallery_items
create policy "matches_team_select" on public.matches
  for select using (public.is_authorized_team_member());
create policy "matches_admin_write" on public.matches
  for all using (public.is_super_admin()) with check (public.is_super_admin());

create policy "innings_team_select" on public.innings
  for select using (public.is_authorized_team_member());
create policy "innings_admin_write" on public.innings
  for all using (public.is_super_admin()) with check (public.is_super_admin());

create policy "deliveries_team_select" on public.deliveries
  for select using (public.is_authorized_team_member());
create policy "deliveries_admin_write" on public.deliveries
  for all using (public.is_super_admin()) with check (public.is_super_admin());

create policy "perf_cards_team_select" on public.performance_cards
  for select using (public.is_authorized_team_member());
create policy "perf_cards_admin_write" on public.performance_cards
  for all using (public.is_super_admin()) with check (public.is_super_admin());

create policy "announcements_team_select" on public.announcements
  for select using (public.is_authorized_team_member());
create policy "announcements_admin_write" on public.announcements
  for all using (public.is_super_admin()) with check (public.is_super_admin());

create policy "gallery_team_select" on public.gallery_items
  for select using (public.is_authorized_team_member());
create policy "gallery_admin_write" on public.gallery_items
  for all using (public.is_super_admin()) with check (public.is_super_admin());

-- notifications (column-guarded by trg_notifications_guard_update)
create policy "notifications_select_own_or_admin" on public.notifications
  for select using (public.is_super_admin() or recipient_user_id = auth.uid());
create policy "notifications_mark_read_own" on public.notifications
  for update using (recipient_user_id = auth.uid())
  with check (recipient_user_id = auth.uid());
create policy "notifications_admin_insert" on public.notifications
  for insert with check (public.is_super_admin());
create policy "notifications_admin_delete" on public.notifications
  for delete using (public.is_super_admin());

-- ----------------------------------------------------------------------------
-- 7. INTERNAL STATS ENGINE & RPC FUNCTIONS
-- ----------------------------------------------------------------------------

-- Internal career-statistics recalculation helper (never granted to clients).
-- Scoring convention (matches DeliveryEvent & ScoringEngine in Flutter):
--   * Batting:
--       - Grouped per (player_id, match_id, innings_number) so highest_score
--         is the best single-innings score (not combined match runs).
--       - Runs off bat count on 'none' and 'noBall' deliveries.
--       - Balls faced count on all deliveries except 'wide'.
--       - batting_average = total_runs / dismissals when dismissals > 0;
--         when dismissals = 0, batting_average = total_runs (0.00 if no innings).
--   * Bowling:
--       - Grouped per (player_id, match_id, innings_number) for best_bowling.
--       - Legal deliveries: extra_type not in ('wide', 'noBall').
--       - Runs conceded by bowler:
--           * 'bye' / 'legBye' -> 0 (not charged to bowler)
--           * 'noBall' -> 1 + runs_off_bat (extra_runs > 1 are byes/leg-byes)
--           * 'wide' / 'none' -> runs_off_bat + extra_runs
create or replace function public._recalculate_all_career_stats_internal()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  with completed_deliveries as (
    select d.*
    from public.deliveries d
    join public.matches m on m.id = d.match_id
    where m.status = 'completed'
  ),
  batting_per_innings as (
    select
      p.id as player_id,
      d.match_id,
      d.innings_number,
      sum(case when d.striker_id = p.id::text and d.extra_type in ('none', 'noBall') then d.runs_off_bat else 0 end) as runs,
      sum(case when d.striker_id = p.id::text and d.extra_type <> 'wide' then 1 else 0 end) as balls,
      bool_or(d.is_wicket and d.dismissed_batter_id = p.id::text and d.dismissal_type <> 'retiredHurt') as is_out
    from public.players p
    join completed_deliveries d
      on d.striker_id = p.id::text or d.non_striker_id = p.id::text or d.dismissed_batter_id = p.id::text
    group by p.id, d.match_id, d.innings_number
  ),
  batting_agg as (
    select
      player_id,
      coalesce(sum(runs), 0)::integer as total_runs,
      coalesce(sum(balls), 0)::integer as total_balls,
      coalesce(max(runs), 0)::integer as highest_score,
      count(*) filter (where is_out)::integer as dismissals
    from batting_per_innings
    group by player_id
  ),
  bowling_per_innings as (
    select
      p.id as player_id,
      d.match_id,
      d.innings_number,
      sum(
        case
          when d.extra_type in ('bye', 'legBye') then 0
          when d.extra_type = 'noBall' then 1 + d.runs_off_bat
          else d.runs_off_bat + d.extra_runs
        end
      ) as runs_conceded,
      sum(case when d.extra_type not in ('wide', 'noBall') then 1 else 0 end) as legal_balls,
      sum(case when d.is_wicket and d.dismissal_type in ('bowled', 'caught', 'lbw', 'stumped', 'hitWicket') then 1 else 0 end) as wickets
    from public.players p
    join completed_deliveries d on d.bowler_id = p.id::text
    group by p.id, d.match_id, d.innings_number
  ),
  best_bowling_ranked as (
    select distinct on (player_id)
      player_id,
      wickets || '/' || runs_conceded as best_bowling
    from bowling_per_innings
    order by player_id, wickets desc, runs_conceded asc
  ),
  bowling_agg as (
    select
      b.player_id,
      coalesce(sum(b.wickets), 0)::integer as total_wickets,
      coalesce(sum(b.runs_conceded), 0)::integer as total_conceded,
      coalesce(sum(b.legal_balls), 0)::integer as total_legal_balls
    from bowling_per_innings b
    group by b.player_id
  ),
  catches_agg as (
    select
      d.fielder_id as player_id,
      count(*)::integer as total_catches
    from completed_deliveries d
    where d.is_wicket and d.dismissal_type = 'caught' and d.fielder_id is not null
    group by d.fielder_id
  ),
  matches_agg as (
    select
      p.id as player_id,
      count(distinct d.match_id)::integer as total_matches
    from public.players p
    join completed_deliveries d
      on d.striker_id = p.id::text
      or d.non_striker_id = p.id::text
      or d.dismissed_batter_id = p.id::text
      or d.bowler_id = p.id::text
      or d.fielder_id = p.id
    group by p.id
  )
  update public.players p
  set
    total_matches = coalesce(ma.total_matches, 0),
    total_runs = coalesce(ba.total_runs, 0),
    highest_score = coalesce(ba.highest_score, 0),
    batting_average = case
      when coalesce(ba.dismissals, 0) = 0 then coalesce(ba.total_runs, 0)::numeric(6,2)
      else round(ba.total_runs::numeric / ba.dismissals, 2)
    end,
    strike_rate = case
      when coalesce(ba.total_balls, 0) = 0 then 0.00
      else round((ba.total_runs::numeric * 100.0) / ba.total_balls, 2)
    end,
    total_wickets = coalesce(bwa.total_wickets, 0),
    bowling_average = case
      when coalesce(bwa.total_wickets, 0) = 0 then 0.00
      else round(bwa.total_conceded::numeric / bwa.total_wickets, 2)
    end,
    economy_rate = case
      when coalesce(bwa.total_legal_balls, 0) = 0 then 0.00
      else round((bwa.total_conceded::numeric * 6.0) / bwa.total_legal_balls, 2)
    end,
    best_bowling = coalesce(bbr.best_bowling, '-'),
    total_catches = coalesce(ca.total_catches, 0),
    updated_at = now()
  from public.players p2
  left join matches_agg ma on ma.player_id = p2.id
  left join batting_agg ba on ba.player_id = p2.id
  left join bowling_agg bwa on bwa.player_id = p2.id
  left join best_bowling_ranked bbr on bbr.player_id = p2.id
  left join catches_agg ca on ca.player_id = p2.id
  where p.id = p2.id;
end;
$$;

-- Trigger on deliveries: automatically recalculates career stats whenever a
-- delivery belonging to a completed match is inserted, updated (checking both OLD
-- and NEW match_ids), or deleted.
create or replace function public.trg_deliveries_recalc_on_completed()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_affects_completed boolean := false;
begin
  if tg_op = 'INSERT' then
    select exists (
      select 1 from public.matches m
      where m.id = new.match_id and m.status = 'completed'
    ) into v_affects_completed;
  elsif tg_op = 'DELETE' then
    select exists (
      select 1 from public.matches m
      where m.id = old.match_id and m.status = 'completed'
    ) into v_affects_completed;
  elsif tg_op = 'UPDATE' then
    select exists (
      select 1 from public.matches m
      where m.id in (old.match_id, new.match_id) and m.status = 'completed'
    ) into v_affects_completed;
  end if;

  if v_affects_completed then
    perform public._recalculate_all_career_stats_internal();
  end if;
  return null;
end;
$$;

drop trigger if exists trg_deliveries_sync_completed_stats on public.deliveries;
create trigger trg_deliveries_sync_completed_stats
  after insert or update or delete on public.deliveries
  for each row execute function public.trg_deliveries_recalc_on_completed();

-- Trigger on matches: recalculates career stats when a match enters/leaves
-- 'completed' status or when a completed match is deleted (covering cascade).
create or replace function public.trg_matches_recalc_on_status_or_delete()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if tg_op = 'DELETE' then
    if old.status = 'completed' then
      perform public._recalculate_all_career_stats_internal();
    end if;
  elsif tg_op = 'UPDATE' then
    if (old.status = 'completed' or new.status = 'completed')
       and old.status is distinct from new.status then
      perform public._recalculate_all_career_stats_internal();
    end if;
  end if;
  return null;
end;
$$;

drop trigger if exists trg_matches_sync_completed_stats on public.matches;
create trigger trg_matches_sync_completed_stats
  after update of status or delete on public.matches
  for each row execute function public.trg_matches_recalc_on_status_or_delete();

-- Admin-callable RPC to manually trigger full career-stats recalculation.
create or replace function public.recalculate_all_career_stats()
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  if not public.is_super_admin() then
    raise exception 'Only Super Admin AK can recalculate career statistics.';
  end if;
  perform public._recalculate_all_career_stats_internal();
end;
$$;

-- Marks a single notification as read for the authenticated recipient.
create or replace function public.mark_notification_read(p_notification_id uuid)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
begin
  update public.notifications
  set is_read = true
  where id = p_notification_id
    and recipient_user_id = auth.uid();
end;
$$;

-- Links a verified Google OAuth user to a pre-registered active player row.
-- Uses auth.users.email_confirmed_at (authoritative in Supabase Auth) rather than
-- relying on a top-level JWT email_verified claim.
-- Keeps public.users.role synchronized with trusted app_metadata on every login.
create or replace function public.link_google_player_account()
returns uuid
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_uid uuid := auth.uid();
  v_email text;
  v_email_confirmed timestamptz;
  v_raw_user_meta jsonb;
  v_player record;
  v_user_active boolean;
  v_expected_role text := case when public.is_super_admin() then 'super_admin' else 'player' end;
begin
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  select lower(trim(email)), email_confirmed_at, raw_user_meta_data
  into v_email, v_email_confirmed, v_raw_user_meta
  from auth.users
  where id = v_uid;

  if v_email is null or v_email = '' or v_email_confirmed is null then
    raise exception 'Verified Google email is required to link your BEYOND 11 account.';
  end if;

  if (v_raw_user_meta ? 'email_verified') and (v_raw_user_meta ->> 'email_verified') = 'false' then
    raise exception 'Verified Google email is required to link your BEYOND 11 account.';
  end if;

  -- Check if user row exists and is disabled
  select is_active into v_user_active from public.users where id = v_uid;
  if found and not v_user_active then
    raise exception 'Access denied: Your account has been disabled by Super Admin AK.';
  end if;

  -- Already-linked branch: verify active status & synchronize trusted role
  select * into v_player from public.players where user_id = v_uid for update;
  if found then
    if not v_player.is_active then
      raise exception 'Access denied: Your player profile is currently inactive.';
    end if;

    insert into public.users (id, email, display_name, role, jersey_number, is_active, photo_url)
    values (v_uid, v_email, v_player.full_name, v_expected_role, v_player.jersey_number, true, v_player.photo_url)
    on conflict (id) do update
      set email = excluded.email,
          role = v_expected_role,
          display_name = excluded.display_name,
          jersey_number = excluded.jersey_number,
          photo_url = coalesce(excluded.photo_url, public.users.photo_url),
          updated_at = now();

    return v_player.id;
  end if;

  -- First-login linking by pre-registered authorized_email
  select * into v_player
  from public.players
  where lower(trim(authorized_email)) = v_email
  for update;

  if not found then
    raise exception 'Access denied: % is not registered in BEYOND 11. Contact Super Admin AK.', v_email;
  end if;

  if not v_player.is_active then
    raise exception 'Access denied: Your player profile is currently inactive.';
  end if;

  if v_player.user_id is not null and v_player.user_id <> v_uid then
    raise exception 'This player profile is already linked to another account.';
  end if;

  insert into public.users (id, email, display_name, role, jersey_number, is_active, photo_url)
  values (
    v_uid,
    v_email,
    v_player.full_name,
    v_expected_role,
    v_player.jersey_number,
    true,
    v_player.photo_url
  )
  on conflict (id) do update
    set email = excluded.email,
        role = v_expected_role,
        display_name = excluded.display_name,
        jersey_number = excluded.jersey_number,
        photo_url = coalesce(excluded.photo_url, public.users.photo_url),
        updated_at = now();

  update public.players
  set user_id = v_uid,
      updated_at = now()
  where id = v_player.id;

  return v_player.id;
end;
$$;

-- Transactional Super Admin review of a player's profile edit request.
create or replace function public.review_profile_edit_request(
  p_request_id uuid,
  p_decision text,
  p_rejection_reason text default null
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_req record;
  v_changes jsonb;
  v_target_user_id uuid;
begin
  if not public.is_super_admin() then
    raise exception 'Only Super Admin AK can review profile edit requests.';
  end if;

  if p_decision not in ('approved', 'rejected') then
    raise exception 'Decision must be approved or rejected.';
  end if;

  select * into v_req
  from public.profile_edit_requests
  where id = p_request_id
  for update;

  if not found then
    raise exception 'Profile edit request not found.';
  end if;

  if v_req.status <> 'pending' then
    raise exception 'Request has already been %.', v_req.status;
  end if;

  v_changes := v_req.changes;
  select user_id into v_target_user_id from public.players where id = v_req.player_id;

  if p_decision = 'approved' then
    update public.players
    set
      full_name = coalesce(v_changes ->> 'fullName', full_name),
      jersey_name = coalesce(v_changes ->> 'jerseyName', jersey_name),
      jersey_number = coalesce((v_changes ->> 'jerseyNumber')::integer, jersey_number),
      date_of_birth = case when v_changes ? 'dateOfBirth' then v_changes ->> 'dateOfBirth' else date_of_birth end,
      batting_style = coalesce(v_changes ->> 'battingStyle', batting_style),
      bowling_style = coalesce(v_changes ->> 'bowlingStyle', bowling_style),
      primary_role = coalesce(v_changes ->> 'primaryRole', primary_role),
      batting_position = coalesce(v_changes ->> 'battingPosition', batting_position),
      inspiration = case when v_changes ? 'inspiration' then v_changes ->> 'inspiration' else inspiration end,
      photo_url = case when v_changes ? 'photoUrl' then v_changes ->> 'photoUrl' else photo_url end,
      updated_at = now()
    where id = v_req.player_id;

    if (v_changes ? 'phone') or (v_changes ? 'emergencyContact') then
      insert into public.player_private_contacts (player_id, phone, emergency_contact, updated_at)
      values (
        v_req.player_id,
        v_changes ->> 'phone',
        v_changes ->> 'emergencyContact',
        now()
      )
      on conflict (player_id) do update
        set
          phone = case when v_changes ? 'phone' then v_changes ->> 'phone' else player_private_contacts.phone end,
          emergency_contact = case when v_changes ? 'emergencyContact' then v_changes ->> 'emergencyContact' else player_private_contacts.emergency_contact end,
          updated_at = now();
    end if;

    if v_target_user_id is not null then
      update public.users
      set
        display_name = coalesce(v_changes ->> 'fullName', display_name),
        jersey_number = coalesce((v_changes ->> 'jerseyNumber')::integer, jersey_number),
        photo_url = case when v_changes ? 'photoUrl' then v_changes ->> 'photoUrl' else photo_url end,
        updated_at = now()
      where id = v_target_user_id;
    end if;
  end if;

  update public.profile_edit_requests
  set
    status = p_decision,
    reviewed_by = auth.uid(),
    reviewed_at = now(),
    rejection_reason = case when p_decision = 'rejected' then nullif(trim(p_rejection_reason), '') else null end
  where id = p_request_id;

  insert into public.audit_logs (
    action, actor_uid, target_player_id, target_uid, request_id,
    previous_values, new_values, rejection_reason
  ) values (
    case when p_decision = 'approved' then 'PROFILE_EDIT_APPROVED' else 'PROFILE_EDIT_REJECTED' end,
    auth.uid(),
    v_req.player_id,
    v_target_user_id,
    p_request_id,
    v_req.previous_values,
    v_changes,
    case when p_decision = 'rejected' then nullif(trim(p_rejection_reason), '') else null end
  );

  insert into public.notifications (recipient_user_id, title, body, type, reference_id)
  values (
    v_req.requested_by_user_id,
    case when p_decision = 'approved' then 'Profile Update Approved' else 'Profile Update Rejected' end,
    case
      when p_decision = 'approved' then 'Your BEYOND 11 profile changes have been approved by Super Admin AK.'
      when nullif(trim(p_rejection_reason), '') is not null then 'Your profile update was rejected: ' || trim(p_rejection_reason)
      else 'Your profile update request was rejected by Super Admin AK.'
    end,
    'profile_review',
    p_request_id::text
  );
end;
$$;

-- Publishes official match result, validates inputs & POTM, and updates career stats.
create or replace function public.publish_match_result(
  p_match_id uuid,
  p_result_summary text,
  p_winner_team text,
  p_margin text,
  p_potm_player_id uuid,
  p_potm_name text
)
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_match_status text;
  v_resolved_potm_name text;
begin
  if not public.is_super_admin() then
    raise exception 'Only Super Admin AK can publish match results.';
  end if;

  if nullif(trim(p_result_summary), '') is null or nullif(trim(p_winner_team), '') is null then
    raise exception 'Result summary and winning team are required.';
  end if;

  select status into v_match_status from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'Match not found.';
  end if;
  if v_match_status = 'cancelled' then
    raise exception 'Cannot publish results for a cancelled match.';
  end if;

  if p_potm_player_id is not null then
    select full_name into v_resolved_potm_name
    from public.players
    where id = p_potm_player_id;
    if not found then
      raise exception 'Selected Player of the Match does not exist.';
    end if;
  else
    v_resolved_potm_name := nullif(trim(p_potm_name), '');
  end if;

  -- Note: setting status = 'completed' fires trg_matches_sync_completed_stats
  -- which recalculates career stats; if already completed, stats are already current.
  update public.matches
  set
    status = 'completed',
    result_summary = trim(p_result_summary),
    winner_team = trim(p_winner_team),
    margin = nullif(trim(p_margin), ''),
    player_of_the_match_id = p_potm_player_id,
    player_of_the_match_name = coalesce(v_resolved_potm_name, nullif(trim(p_potm_name), '')),
    updated_at = now()
  where id = p_match_id;

  insert into public.audit_logs (action, actor_uid, target_player_id, new_values)
  values (
    'PUBLISH_MATCH_RESULT',
    auth.uid(),
    p_potm_player_id,
    jsonb_build_object(
      'matchId', p_match_id,
      'resultSummary', trim(p_result_summary),
      'winnerTeam', trim(p_winner_team),
      'margin', nullif(trim(p_margin), ''),
      'potmName', coalesce(v_resolved_potm_name, p_potm_name)
    )
  );
end;
$$;

-- ----------------------------------------------------------------------------
-- 8. LEAST-PRIVILEGE TABLE & FUNCTION GRANTS
-- ----------------------------------------------------------------------------

revoke all on all tables in schema public from anon, authenticated;

grant select on
  public.users,
  public.players,
  public.player_private_contacts,
  public.profile_edit_requests,
  public.audit_logs,
  public.matches,
  public.innings,
  public.deliveries,
  public.performance_cards,
  public.announcements,
  public.notifications,
  public.gallery_items
to authenticated;

grant insert on public.profile_edit_requests to authenticated;
grant update on public.notifications to authenticated;

-- Admin-managed tables (RLS restricts all writes exclusively to is_super_admin())
grant insert, update, delete on
  public.users,
  public.players,
  public.player_private_contacts,
  public.matches,
  public.innings,
  public.deliveries,
  public.performance_cards,
  public.announcements,
  public.notifications,
  public.gallery_items
to authenticated;

-- Revoke PUBLIC, anon, and authenticated on all internal/trigger functions
revoke all on function public.set_updated_at() from public, anon, authenticated;
revoke all on function public.normalize_email_fields() from public, anon, authenticated;
revoke all on function public.sync_player_active_to_user() from public, anon, authenticated;
revoke all on function public.guard_notification_update() from public, anon, authenticated;
revoke all on function public.populate_profile_edit_request_snapshot() from public, anon, authenticated;
revoke all on function public._recalculate_all_career_stats_internal() from public, anon, authenticated;
revoke all on function public.trg_deliveries_recalc_on_completed() from public, anon, authenticated;
revoke all on function public.trg_matches_recalc_on_status_or_delete() from public, anon, authenticated;

-- Revoke PUBLIC & anon and grant only to authenticated for RPCs & RLS helpers
revoke all on function public.is_super_admin() from public, anon;
revoke all on function public.is_authorized_team_member() from public, anon;
revoke all on function public.mark_notification_read(uuid) from public, anon;
revoke all on function public.link_google_player_account() from public, anon;
revoke all on function public.review_profile_edit_request(uuid, text, text) from public, anon;
revoke all on function public.recalculate_all_career_stats() from public, anon;
revoke all on function public.publish_match_result(uuid, text, text, text, uuid, text) from public, anon;

grant execute on function public.is_super_admin() to authenticated;
grant execute on function public.is_authorized_team_member() to authenticated;
grant execute on function public.mark_notification_read(uuid) to authenticated;
grant execute on function public.link_google_player_account() to authenticated;
grant execute on function public.review_profile_edit_request(uuid, text, text) to authenticated;
grant execute on function public.recalculate_all_career_stats() to authenticated;
grant execute on function public.publish_match_result(uuid, text, text, text, uuid, text) to authenticated;

-- ----------------------------------------------------------------------------
-- 9. IDEMPOTENT REALTIME PUBLICATION
-- ----------------------------------------------------------------------------

do $$
declare
  v_table text;
  v_tables text[] := array[
    'players',
    'profile_edit_requests',
    'announcements',
    'matches',
    'innings',
    'deliveries',
    'notifications'
  ];
begin
  foreach v_table in array v_tables loop
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = v_table
    ) then
      execute format('alter publication supabase_realtime add table public.%I', v_table);
    end if;
  end loop;
end
$$;
