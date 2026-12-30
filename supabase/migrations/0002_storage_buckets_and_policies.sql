-- ============================================================================
-- BEYOND 11 – Supabase Storage Buckets & Access Policies (Revised)
-- Review-only migration: do NOT execute until approved.
-- ============================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('player-avatars', 'player-avatars', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('profile-requests', 'profile-requests', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('announcements', 'announcements', false, 5242880, array['image/jpeg', 'image/png', 'image/webp']),
  ('performance-cards', 'performance-cards', false, 10485760, array['image/png']),
  ('gallery', 'gallery', false, 20971520, array['image/jpeg', 'image/png', 'image/webp', 'video/mp4'])
on conflict (id) do nothing;

-- Team members can read approved media across official buckets.
create policy "storage_team_read" on storage.objects
  for select using (
    bucket_id in ('player-avatars', 'announcements', 'performance-cards', 'gallery')
    and public.is_authorized_team_member()
  );

-- Only Super Admin AK can write/update/delete official team media.
create policy "storage_admin_write" on storage.objects
  for all using (
    bucket_id in ('player-avatars', 'announcements', 'performance-cards', 'gallery')
    and public.is_super_admin()
  )
  with check (
    bucket_id in ('player-avatars', 'announcements', 'performance-cards', 'gallery')
    and public.is_super_admin()
  );

-- Staged profile photos: players can read & upload only inside profile-requests/{auth.uid()}/...
create policy "storage_profile_requests_read" on storage.objects
  for select using (
    bucket_id = 'profile-requests'
    and (
      public.is_super_admin()
      or (
        public.is_authorized_team_member()
        and (storage.foldername(name))[1] = auth.uid()::text
      )
    )
  );

create policy "storage_profile_requests_player_insert" on storage.objects
  for insert with check (
    bucket_id = 'profile-requests'
    and public.is_authorized_team_member()
    and (storage.foldername(name))[1] = auth.uid()::text
  );

-- Super Admin AK has controlled update/delete on profile-requests for reviewed/rejected uploads.
create policy "storage_profile_requests_admin_update" on storage.objects
  for update using (
    bucket_id = 'profile-requests'
    and public.is_super_admin()
  )
  with check (
    bucket_id = 'profile-requests'
    and public.is_super_admin()
  );

create policy "storage_profile_requests_admin_delete" on storage.objects
  for delete using (
    bucket_id = 'profile-requests'
    and public.is_super_admin()
  );
