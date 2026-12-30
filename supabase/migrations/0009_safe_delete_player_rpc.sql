-- ============================================================================
-- BEYOND 11 — 0009 Safe Atomic Player Deletion RPC (Super Admin Only)
-- ============================================================================
-- Permanently deletes a player ONLY if:
--   1. Caller is Super Admin (public.is_super_admin()).
--   2. Target player is not the caller's own Super Admin profile.
--   3. Target player has NO historical references in matches, deliveries,
--      performance_cards, or aggregated career statistics.
-- Dependent non-historical rows (profile_edit_requests, player_private_contacts)
-- are removed atomically in the same transaction. auth.users / public.users
-- are intentionally preserved.
-- ============================================================================

create or replace function public.delete_player_safely(p_player_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_player record;
  v_has_history boolean := false;
begin
  if not public.is_super_admin() then
    raise exception 'Only Super Admin AK can delete players.';
  end if;

  if p_player_id is null then
    raise exception 'Player ID is required.';
  end if;

  select *
  into v_player
  from public.players
  where id = p_player_id
  for update;

  if not found then
    raise exception 'Player record not found.';
  end if;

  if v_player.user_id is not null and v_player.user_id = auth.uid() then
    raise exception 'You cannot delete your own Super Admin player profile.';
  end if;

  select exists (
    select 1
    from public.matches m
    where m.player_of_the_match_id = p_player_id
       or m.assigned_scorer_id = p_player_id
       or m.backup_scorer_id = p_player_id
       or p_player_id::text = any(m.playing_xi_ids)
       or p_player_id::text = any(m.substitute_ids)
       or m.captain_id = p_player_id::text
       or m.wicketkeeper_id = p_player_id::text
  )
  or exists (
    select 1
    from public.deliveries d
    where d.striker_id = p_player_id::text
       or d.non_striker_id = p_player_id::text
       or d.bowler_id = p_player_id::text
       or d.dismissed_batter_id = p_player_id::text
       or d.fielder_id = p_player_id
  )
  or exists (
    select 1
    from public.performance_cards pc
    where pc.player_id = p_player_id
  )
  or (
    coalesce(v_player.total_matches, 0) > 0
    or coalesce(v_player.total_runs, 0) > 0
    or coalesce(v_player.total_wickets, 0) > 0
  )
  into v_has_history;

  if v_has_history then
    raise exception 'This player has historical match records and cannot be permanently deleted. Deactivate the player instead.';
  end if;

  delete from public.profile_edit_requests where player_id = p_player_id;
  delete from public.player_private_contacts where player_id = p_player_id;
  delete from public.players where id = p_player_id;
end;
$$;

revoke all on function public.delete_player_safely(uuid) from public, anon;
grant execute on function public.delete_player_safely(uuid) to authenticated;
