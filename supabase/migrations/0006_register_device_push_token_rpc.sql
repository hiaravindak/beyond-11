-- ============================================================================
-- BEYOND 11 — 0006 Secure Same-Device FCM Token Ownership Transfer RPC
-- ============================================================================
-- Hardened SECURITY DEFINER RPC (search_path = '') that serializes concurrent
-- registrations of the same physical token using pg_advisory_xact_lock,
-- validates caller identity and supported platform/provider values, and
-- transfers active ownership without weakening device_push_tokens RLS.
-- ============================================================================

create or replace function public.register_device_push_token(
  p_token text,
  p_platform text default 'android',
  p_provider text default 'fcm'
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := pg_catalog.btrim(coalesce(p_token, ''));
  v_platform text := pg_catalog.lower(
    coalesce(nullif(pg_catalog.btrim(p_platform), ''), 'android')
  );
  v_provider text := pg_catalog.lower(
    coalesce(nullif(pg_catalog.btrim(p_provider), ''), 'fcm')
  );
begin
  if v_uid is null then
    raise exception 'Authentication required.';
  end if;

  if v_token = '' then
    raise exception 'Device push token is required.';
  end if;

  if v_platform not in ('android', 'ios', 'web') then
    raise exception 'Unsupported push platform: %', v_platform;
  end if;

  if v_provider not in ('fcm', 'apns') then
    raise exception 'Unsupported push provider: %', v_provider;
  end if;

  if not exists (
    select 1
    from public.users u
    where u.id = v_uid
      and u.is_active = true
  ) then
    raise exception 'Active BEYOND 11 user account required.';
  end if;

  -- Serialize concurrent registrations of the same physical token across users.
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(v_token, 0));

  -- Deactivate previous ownership of this exact physical token only.
  update public.device_push_tokens
  set is_active = false,
      updated_at = pg_catalog.now()
  where token = v_token
    and user_id <> v_uid
    and is_active = true;

  -- Register or reactivate the token for the authenticated caller.
  -- Relies on unique (user_id, token) defined in 0004.
  insert into public.device_push_tokens (
    user_id,
    token,
    platform,
    provider,
    is_active,
    updated_at
  )
  values (
    v_uid,
    v_token,
    v_platform,
    v_provider,
    true,
    pg_catalog.now()
  )
  on conflict (user_id, token) do update
    set platform = excluded.platform,
        provider = excluded.provider,
        is_active = true,
        updated_at = pg_catalog.now();
end;
$$;

revoke all on function public.register_device_push_token(text, text, text) from public, anon;
grant execute on function public.register_device_push_token(text, text, text) to authenticated;
