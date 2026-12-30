-- ============================================================================
-- BEYOND 11 — 0007 Super Admin Notification on New Profile Edit Request
-- ============================================================================
-- Automatically creates an in-app notification for active Super Admin(s)
-- whenever a player submits a new pending profile_edit_requests row.
-- (FCM device push for this event can be triggered via a Supabase Database
-- Webhook on public.notifications -> send-push-notification Edge Function.)
-- ============================================================================

create or replace function public.notify_admin_on_profile_request()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player_label text;
begin
  if new.status <> 'pending' then
    return new;
  end if;

  v_player_label := coalesce(
    nullif(pg_catalog.btrim(new.player_name), ''),
    'A BEYOND 11 player'
  );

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
    'New Profile Edit Request',
    v_player_label || ' submitted profile changes for your review.',
    'admin_alert',
    new.id::text,
    false
  from public.users u
  where u.role = 'super_admin'
    and u.is_active = true
    and u.id <> new.requested_by_user_id;

  return new;
end;
$$;

revoke all on function public.notify_admin_on_profile_request() from public, anon, authenticated;

drop trigger if exists trg_profile_edit_requests_notify_admin on public.profile_edit_requests;
create trigger trg_profile_edit_requests_notify_admin
  after insert on public.profile_edit_requests
  for each row execute function public.notify_admin_on_profile_request();
