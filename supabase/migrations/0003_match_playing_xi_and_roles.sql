-- ============================================================================
-- BEYOND 11 – Playing XI, Batting Order, Captain, Wicketkeeper & Substitutes
-- Additive, non-destructive migration preserving existing records & RLS.
-- ============================================================================

alter table public.matches
  add column if not exists playing_xi_ids text[] not null default '{}',
  add column if not exists substitute_ids text[] not null default '{}',
  add column if not exists captain_id text,
  add column if not exists wicketkeeper_id text;

alter table public.matches
  drop constraint if exists matches_status_check;

alter table public.matches
  add constraint matches_status_check
  check (status in ('upcoming', 'live', 'completed', 'abandoned', 'cancelled'));
