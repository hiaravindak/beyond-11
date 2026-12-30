-- ============================================================================
-- BEYOND 11 – Rollback Script for Phase 1 Supabase Migration (Revised)
-- ============================================================================
-- WARNING: DESTRUCTIVE OPERATION!
-- Running this script permanently drops all BEYOND 11 tables, rows, triggers,
-- RLS policies, and RPC functions in the `public` schema.
--
-- SAFETY: This script intentionally DOES NOT delete `auth.users`,
-- `storage.objects`, or `storage.buckets` so uploaded media and user auth
-- records are not silently lost.
-- ============================================================================

-- 1. Drop triggers first
drop trigger if exists trg_notifications_guard_update on public.notifications;
drop trigger if exists trg_announcements_updated_at on public.announcements;
drop trigger if exists trg_innings_updated_at on public.innings;
drop trigger if exists trg_matches_updated_at on public.matches;
drop trigger if exists trg_private_contacts_updated_at on public.player_private_contacts;
drop trigger if exists trg_players_sync_active on public.players;
drop trigger if exists trg_players_updated_at on public.players;
drop trigger if exists trg_players_normalize_email on public.players;
drop trigger if exists trg_users_updated_at on public.users;
drop trigger if exists trg_users_normalize_email on public.users;

-- 2. Drop Storage RLS policies (does NOT delete buckets or uploaded files)
drop policy if exists "storage_profile_requests_admin_delete" on storage.objects;
drop policy if exists "storage_profile_requests_admin_update" on storage.objects;
drop policy if exists "storage_profile_requests_player_insert" on storage.objects;
drop policy if exists "storage_profile_requests_read" on storage.objects;
drop policy if exists "storage_admin_write" on storage.objects;
drop policy if exists "storage_team_read" on storage.objects;

-- 3. Drop tables in strict child-to-parent dependency order (DESTRUCTIVE)
drop table if exists public.gallery_items cascade;
drop table if exists public.notifications cascade;
drop table if exists public.announcements cascade;
drop table if exists public.performance_cards cascade;
drop table if exists public.deliveries cascade;
drop table if exists public.innings cascade;
drop table if exists public.matches cascade;
drop table if exists public.audit_logs cascade;
drop table if exists public.profile_edit_requests cascade;
drop table if exists public.player_private_contacts cascade;
drop table if exists public.players cascade;
drop table if exists public.users cascade;

-- 4. Drop RPCs and helper/trigger functions
drop function if exists public.publish_match_result(uuid, text, text, text, uuid, text);
drop function if exists public.recalculate_all_career_stats();
drop function if exists public.trg_matches_recalc_on_status_or_delete();
drop function if exists public.trg_deliveries_recalc_on_completed();
drop function if exists public._recalculate_all_career_stats_internal();
drop function if exists public.review_profile_edit_request(uuid, text, text);
drop function if exists public.link_google_player_account();
drop function if exists public.mark_notification_read(uuid);
drop function if exists public.is_authorized_team_member();
drop function if exists public.is_super_admin();
drop function if exists public.populate_profile_edit_request_snapshot();
drop function if exists public.guard_notification_update();
drop function if exists public.sync_player_active_to_user();
drop function if exists public.normalize_email_fields();
drop function if exists public.set_updated_at();

-- ============================================================================
-- OPTIONAL SEPARATE CLEANUP (INTENTIONAL MANUAL STEP ONLY)
-- ============================================================================
-- If you intentionally want to remove uploaded Storage files and buckets,
-- run the following separately AFTER verifying backups:
--
--   delete from storage.objects
--   where bucket_id in ('player-avatars', 'profile-requests', 'announcements', 'performance-cards', 'gallery');
--   delete from storage.buckets
--   where id in ('player-avatars', 'profile-requests', 'announcements', 'performance-cards', 'gallery');
-- ============================================================================
