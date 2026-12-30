-- ============================================================================
-- BEYOND 11 – Match Operations, Authorised Live Scorer, Opponent Squad,
-- Delivery Commentary & Push Notification Token/Preference Tables
-- Additive, non-destructive migration preserving existing records & RLS.
-- ============================================================================

-- 1. Opponent squad, match notes, and authorised live scorer fields on matches
alter table public.matches
  add column if not exists opponent_players text[] not null default '{}',
  add column if not exists opponent_captain text,
  add column if not exists opponent_wicketkeeper text,
  add column if not exists match_notes text,
  add column if not exists assigned_scorer_id uuid references public.players(id) on delete set null,
  add column if not exists assigned_scorer_user_id uuid references public.users(id) on delete set null,
  add column if not exists backup_scorer_id uuid references public.players(id) on delete set null,
  add column if not exists backup_scorer_user_id uuid references public.users(id) on delete set null,
  add column if not exists active_scorer_user_id uuid references public.users(id) on delete set null,
  add column if not exists active_scorer_claimed_at timestamptz;

-- 2. Delivery commentary
alter table public.deliveries
  add column if not exists commentary text;

-- 3. Authorised match scorer check (keeps scorer role separate from Super Admin)
create or replace function public.is_match_scorer(p_match_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select
    public.is_super_admin()
    or exists (
      select 1
      from public.matches m
      where m.id = p_match_id
        and public.is_authorized_team_member()
        and (
          m.assigned_scorer_user_id = auth.uid()
          or m.backup_scorer_user_id = auth.uid()
        )
    );
$$;

revoke all on function public.is_match_scorer(uuid) from public, anon;
grant execute on function public.is_match_scorer(uuid) to authenticated;

-- Allow authorised match scorers to write innings & deliveries without granting Super Admin
drop policy if exists "innings_admin_write" on public.innings;
drop policy if exists "innings_scorer_write" on public.innings;
create policy "innings_scorer_write" on public.innings
  for all using (public.is_match_scorer(match_id))
  with check (public.is_match_scorer(match_id));

drop policy if exists "deliveries_admin_write" on public.deliveries;
drop policy if exists "deliveries_scorer_write" on public.deliveries;
create policy "deliveries_scorer_write" on public.deliveries
  for all using (public.is_match_scorer(match_id))
  with check (public.is_match_scorer(match_id));

-- Single-active-scorer claim & handover RPC
create or replace function public.claim_match_scorer(
  p_match_id uuid,
  p_force boolean default false
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_match public.matches%rowtype;
begin
  if v_uid is null or not public.is_match_scorer(p_match_id) then
    raise exception 'You are not authorised to score this match.';
  end if;

  select * into v_match from public.matches where id = p_match_id for update;
  if not found then
    raise exception 'Match not found.';
  end if;

  if v_match.active_scorer_user_id is not null
     and v_match.active_scorer_user_id <> v_uid
     and not p_force then
    return jsonb_build_object(
      'claimed', false,
      'active_scorer_user_id', v_match.active_scorer_user_id,
      'message', 'Another authorised scorer is currently active on this match.'
    );
  end if;

  update public.matches
  set active_scorer_user_id = v_uid,
      active_scorer_claimed_at = now()
  where id = p_match_id;

  insert into public.audit_logs (action, actor_uid, new_values)
  values (
    case when p_force then 'scorer_handover' else 'scorer_claimed' end,
    v_uid,
    jsonb_build_object('match_id', p_match_id, 'scorer_user_id', v_uid)
  );

  return jsonb_build_object(
    'claimed', true,
    'active_scorer_user_id', v_uid
  );
end;
$$;

revoke all on function public.claim_match_scorer(uuid, boolean) from public, anon;
grant execute on function public.claim_match_scorer(uuid, boolean) to authenticated;

-- 4. Device push tokens (Android FCM / OneSignal) & notification preferences
create table if not exists public.device_push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  token text not null,
  platform text not null default 'android',
  provider text not null default 'fcm',
  is_active boolean not null default true,
  updated_at timestamptz not null default now(),
  unique (user_id, token)
);

alter table public.device_push_tokens enable row level security;

create policy "device_tokens_own_all" on public.device_push_tokens
  for all using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

create table if not exists public.notification_preferences (
  user_id uuid primary key references public.users(id) on delete cascade,
  match_scheduled boolean not null default true,
  match_live boolean not null default true,
  match_result boolean not null default true,
  announcements boolean not null default true,
  profile_updates boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.notification_preferences enable row level security;

create policy "notification_prefs_own_all" on public.notification_preferences
  for all using (auth.uid() = user_id)
  with check (auth.uid() = user_id);
