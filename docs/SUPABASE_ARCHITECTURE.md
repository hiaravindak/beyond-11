# BEYOND 11 – Supabase Architecture & Migration Plan (Revised)

## 1. Schema Mapping to Existing Dart Models
| Existing Dart Model | Supabase Table | Key Notes |
|---|---|---|
| `AppUser` | `public.users` | Linked to `auth.users(id)`; `email` normalized lowercase; `role` synced from `auth.jwt() -> 'app_metadata' ->> 'role'`. |
| `PlayerProfile` | `public.players` | Pre-registered by `authorized_email` (case-insensitive unique); `user_id` linked on first verified Google OAuth sign-in; `is_active` syncs to `users.is_active`. |
| `PrivatePlayerContact` | `public.player_private_contacts` | 1:1 with `players`; RLS restricts `SELECT` to owning active player & Super Admin AK. |
| `ProfileEditRequest` | `public.profile_edit_requests` | `previous_values` & `changes` stored as `jsonb`; direct `UPDATE` disabled—reviewed exclusively via `review_profile_edit_request()`. |
| `AuditLogEntry` | `public.audit_logs` | Append-only via `SECURITY DEFINER` RPCs; readable only by Super Admin AK. |
| `Announcement` | `public.announcements` | Supports all 6 categories, `expiry_date`, optional `match_id` FK, and `push_sent`. |
| `CricketMatch` | `public.matches` | Supports `overs10/15/20/25/custom`, `upcoming/live/completed/cancelled`, and `player_of_the_match_id`. |
| `InningsConfig` | `public.innings` | Deterministic `id = '${matchId}_inn$inningsNumber'`; `unique (match_id, innings_number)`. |
| `DeliveryEvent` | `public.deliveries` | Composite FK `(match_id, innings_number)` -> `innings`; `striker_id`/`bowler_id` are `text` (BEYOND 11 UUIDs + `ext_` opposition IDs); `fielder_id` FK -> `players(id)`. |
| `PerformanceCardData` | `public.performance_cards` | Deterministic `id` + `unique (match_id, player_id, card_type)` prevents duplicate cards. |
| `AppNotification` | `public.notifications` | Column-guarded by `trg_notifications_guard_update` (players can only mark `is_read = true`) + `mark_notification_read()` RPC. |
| *(New)* Gallery | `public.gallery_items` | Supports team photos & match highlights linked optionally to `matches(id)`. |

## 2. First-Login Google OAuth Linking & Security Guarantees
1. Super Admin AK pre-registers each of the 14 players in `public.players` with their Google `authorized_email`, `full_name`, `jersey_number`, and role info (`user_id` starts `NULL`).
2. When a player signs in with Google OAuth, Flutter calls `supabase.rpc('link_google_player_account')`.
3. `link_google_player_account()` verifies:
   - `auth.users.email_confirmed_at IS NOT NULL` (authoritative email confirmation timestamp in Supabase Auth).
   - If `raw_user_meta_data.email_verified` is explicitly `'false'`, the account is rejected.
   - User and player records are `is_active = true` (repeated logins return the linked `player.id` idempotently while keeping `users.role` synced with trusted `app_metadata`; inactive accounts are rejected).
   - Unknown Google accounts are rejected and never granted team or admin access.
4. **Super Admin AK (#33)** is designated exclusively via Supabase `app_metadata`:
   ```sql
   update auth.users
   set raw_app_meta_data = raw_app_meta_data || '{"role": "super_admin", "jersey_number": 33}'::jsonb
   where email = '<AK_GOOGLE_EMAIL>';
   ```

## 3. Career Statistics Recalculation
Career statistics on `public.players` are recalculated strictly from `matches where status = 'completed'` and their `deliveries` through:
- `publish_match_result()` (sets `status = 'completed'`, which fires `trg_matches_sync_completed_stats`).
- Delivery changes (`INSERT`, `UPDATE`, `DELETE` on `public.deliveries`) affecting a `completed` match via `trg_deliveries_sync_completed_stats`.
- Match status transitions into or out of `'completed'`, or deletion of a `'completed'` match, via `trg_matches_sync_completed_stats`.
- Super Admin manual recalculation via `public.recalculate_all_career_stats()` when needed.

## 4. Deployment Order (After Approval)
1. Run [0001_initial_schema_and_rls.sql](file:///d:/03_Work/B11_Mobile_App/supabase/migrations/0001_initial_schema_and_rls.sql) in the Supabase SQL Editor.
2. Run [0002_storage_buckets_and_policies.sql](file:///d:/03_Work/B11_Mobile_App/supabase/migrations/0002_storage_buckets_and_policies.sql).
3. Bootstrap Super Admin AK's `app_metadata` and pre-register the 14 players in `public.players`.

## 5. Emergency Rollback
- **Do not run during normal deployment.**
- Only in an emergency rollback scenario where you need to drop all `public` tables, triggers, policies, and RPCs without deleting `auth.users` or Storage buckets/objects, run [rollback.sql](file:///d:/03_Work/B11_Mobile_App/supabase/rollback.sql).
