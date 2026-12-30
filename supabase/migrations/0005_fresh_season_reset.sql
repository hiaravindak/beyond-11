-- ============================================================================
-- BEYOND 11 — 0005 Fresh Season Reset (Safe Historical Data & Stats Reset)
-- ============================================================================
-- Clears all historical matches, innings, ball-by-ball deliveries, performance
-- cards, and old in-app notifications, resets aggregated player career stats
-- to zero, and seeds a single idempotent welcome notification per registered
-- user.
--
-- PRESERVES:
--   - auth.users and public.users (including AK's Super Admin role)
--   - public.players (names, jersey names/numbers, roles, active status)
--   - public.player_private_contacts, public.profile_edit_requests
--   - public.device_push_tokens and public.notification_preferences
-- ============================================================================

begin;

-- 1. Remove all historical match-related records in dependency order.
--    (deliveries -> innings -> performance_cards -> matches)
delete from public.deliveries;
delete from public.innings;
delete from public.performance_cards;
delete from public.announcements where match_id is not null;
delete from public.matches;

-- 2. Recalculate & explicitly zero all player career statistics.
select public._recalculate_all_career_stats_internal();

update public.players
set
  total_matches = 0,
  total_runs = 0,
  highest_score = 0,
  batting_average = 0.00,
  strike_rate = 0.00,
  total_wickets = 0,
  bowling_average = 0.00,
  economy_rate = 0.00,
  best_bowling = '-',
  total_catches = 0;

-- 3. Clear all old in-app notifications (prevents stale match/admin alerts).
delete from public.notifications;

-- 4. Insert exactly one welcome notification per registered user account.
insert into public.notifications (
  recipient_user_id,
  title,
  body,
  type,
  reference_id,
  is_read
)
select
  u.id,
  'Welcome to BEYOND 11',
  'Welcome to BEYOND 11! Your team profile is ready. Get set for the new cricket season!',
  'welcome',
  'fresh_season_welcome_v1',
  false
from public.users u
where not exists (
  select 1
  from public.notifications n
  where n.recipient_user_id = u.id
    and n.type = 'welcome'
    and n.reference_id = 'fresh_season_welcome_v1'
);

commit;
