// BEYOND 11 – Server-Side Match Reminder Dispatcher (Supabase Edge Function)
//
// Invoked on an hourly/daily schedule (e.g. Supabase Cron / pg_cron) with
// Authorization: Bearer <WEBHOOK_AUTH_SECRET> (or SUPABASE_SERVICE_ROLE_KEY).
// Sends 2-day and 1-day match reminders in Asia/Kolkata (IST) for upcoming
// matches, records dispatches in public.match_reminder_dispatches to prevent
// duplicates, and delegates push delivery to send-push-notification.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

export type ReminderKind = '2_days' | '1_day';

const IST_DATE_FMT = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'Asia/Kolkata',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
});

const IST_TIME_FMT = new Intl.DateTimeFormat('en-IN', {
  timeZone: 'Asia/Kolkata',
  day: '2-digit',
  month: 'short',
  hour: '2-digit',
  minute: '2-digit',
  hour12: true,
});

function toIstDateString(date: Date): string {
  return IST_DATE_FMT.format(date); // YYYY-MM-DD in Asia/Kolkata
}

function parseIsoDateDays(yyyyMmDd: string): number {
  const [y, m, d] = yyyyMmDd.split('-').map(Number);
  return Math.floor(Date.UTC(y, m - 1, d) / 86_400_000);
}

export function computeIstReminderKind(
  nowUtc: Date,
  matchDateUtc: Date,
): { kind: ReminderKind; matchDateIst: string } | null {
  if (matchDateUtc.getTime() <= nowUtc.getTime()) {
    return null;
  }
  const todayIst = toIstDateString(nowUtc);
  const matchDateIst = toIstDateString(matchDateUtc);
  const dayDiff = parseIsoDateDays(matchDateIst) - parseIsoDateDays(todayIst);
  if (dayDiff === 2) return { kind: '2_days', matchDateIst };
  if (dayDiff === 1) return { kind: '1_day', matchDateIst };
  return null;
}

export function isTrustedReminderToken(
  bearerToken: string,
  serviceKey: string,
  webhookSecret: string,
): boolean {
  if (!bearerToken) return false;
  if (serviceKey.length > 0 && bearerToken === serviceKey) return true;
  if (webhookSecret.length > 0 && bearerToken === webhookSecret) return true;
  return false;
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    try {
      if (req.method !== 'POST') {
        return jsonResponse(405, { error: 'Method not allowed' });
      }

      const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
      const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
      const webhookSecret = Deno.env.get('WEBHOOK_AUTH_SECRET') ?? '';

      if (!supabaseUrl || !serviceKey) {
        return jsonResponse(500, {
          error: 'Supabase server credentials not configured',
        });
      }

      const authHeader = req.headers.get('Authorization') ?? '';
      const bearerToken = authHeader.replace(/^Bearer\s+/i, '').trim();
      if (!isTrustedReminderToken(bearerToken, serviceKey, webhookSecret)) {
        return jsonResponse(401, { error: 'Unauthorized' });
      }

      const supabase = createClient(supabaseUrl, serviceKey);
      const now = new Date();

      const { data: matches, error: matchErr } = await supabase
        .from('matches')
        .select('id, title, opponent, venue, match_date, status')
        .eq('status', 'upcoming')
        .gt('match_date', now.toISOString());

      if (matchErr) {
        return jsonResponse(500, { error: 'Failed to load upcoming matches' });
      }

      const { data: activeUsers, error: userErr } = await supabase
        .from('users')
        .select('id')
        .eq('is_active', true);

      if (userErr) {
        return jsonResponse(500, { error: 'Failed to load active users' });
      }

      const recipientIds = (activeUsers ?? [])
        .map((u) => u.id as string)
        .filter((id) => id.length > 0);

      let dispatched = 0;
      let skipped = 0;
      let failed = 0;
      const errors: Array<{ match_id: string; step: string; detail: string }> =
        [];

      for (const m of matches ?? []) {
        const matchDate = new Date(m.match_date as string);
        if (Number.isNaN(matchDate.getTime())) continue;

        const computed = computeIstReminderKind(now, matchDate);
        if (!computed) continue;

        // Atomically claim (or reclaim after lease expiry / failure) this reminder.
        const { data: claimRows, error: claimErr } = await supabase.rpc(
          'claim_match_reminder_dispatch',
          {
            p_match_id: m.id,
            p_reminder_kind: computed.kind,
            p_scheduled_for_ist: computed.matchDateIst,
          },
        );

        if (claimErr) {
          failed += 1;
          errors.push({
            match_id: m.id as string,
            step: 'claim_dispatch',
            detail: 'Failed to claim reminder dispatch',
          });
          continue;
        }

        const claim = Array.isArray(claimRows) && claimRows.length > 0
          ? (claimRows[0] as { id: string; in_app_sent: boolean })
          : null;

        if (!claim) {
          skipped += 1;
          continue;
        }

        const label =
          computed.kind === '2_days' ? 'In 2 Days' : 'Tomorrow';
        const title = `Match Reminder (${label}): BEYOND 11 vs ${m.opponent}`;
        const whenIst = IST_TIME_FMT.format(matchDate);
        const body = `${m.title} at ${m.venue} on ${whenIst} IST.`;
        const idempotencyKey =
          `reminder:${m.id as string}:${computed.kind}:${computed.matchDateIst}`;

        if (recipientIds.length > 0) {
          if (!claim.in_app_sent) {
            const { data: existingNotifs, error: existingNotifsErr } =
              await supabase
                .from('notifications')
                .select('recipient_user_id')
                .eq('type', 'match_scheduled')
                .eq('reference_id', m.id as string)
                .eq('title', title)
                .in('recipient_user_id', recipientIds);

            if (existingNotifsErr) {
              const { error: failErr } = await supabase
                .from('match_reminder_dispatches')
                .update({ status: 'failed' })
                .eq('id', claim.id);
              failed += 1;
              errors.push({
                match_id: m.id as string,
                step: 'check_notifications',
                detail: failErr
                  ? 'Failed to check notifications and failed to mark dispatch failed'
                  : 'Failed to check existing in-app notifications',
              });
              continue;
            }

            const alreadyNotified = new Set(
              (existingNotifs ?? []).map(
                (n: Record<string, unknown>) => n.recipient_user_id as string,
              ),
            );
            const pendingRecipientIds = recipientIds.filter(
              (uid) => !alreadyNotified.has(uid),
            );

            if (pendingRecipientIds.length > 0) {
              const rows = pendingRecipientIds.map((uid) => ({
                recipient_user_id: uid,
                title,
                body,
                type: 'match_scheduled',
                reference_id: m.id as string,
                is_read: false,
              }));
              const { error: notifErr } = await supabase
                .from('notifications')
                .insert(rows);

              if (notifErr) {
                const { error: failErr } = await supabase
                  .from('match_reminder_dispatches')
                  .update({ status: 'failed' })
                  .eq('id', claim.id);
                failed += 1;
                errors.push({
                  match_id: m.id as string,
                  step: 'insert_notifications',
                  detail: failErr
                    ? 'Failed to insert notifications and failed to mark dispatch failed'
                    : 'Failed to insert in-app notifications',
                });
                continue;
              }
            }

            const { error: inAppFlagErr } = await supabase
              .from('match_reminder_dispatches')
              .update({ in_app_sent: true })
              .eq('id', claim.id);

            if (inAppFlagErr) {
              const { error: failErr } = await supabase
                .from('match_reminder_dispatches')
                .update({ status: 'failed' })
                .eq('id', claim.id);
              failed += 1;
              errors.push({
                match_id: m.id as string,
                step: 'record_in_app_sent',
                detail: failErr
                  ? 'Failed to persist in_app_sent and failed to mark dispatch failed'
                  : 'Failed to persist in_app_sent flag',
              });
              continue;
            }
          }

          try {
            const pushRes = await fetch(
              `${supabaseUrl}/functions/v1/send-push-notification`,
              {
                method: 'POST',
                headers: {
                  Authorization: `Bearer ${serviceKey}`,
                  'Content-Type': 'application/json',
                },
                body: JSON.stringify({
                  recipient_user_ids: recipientIds,
                  title,
                  body,
                  type: 'match_scheduled',
                  reference_id: m.id as string,
                  idempotency_key: idempotencyKey,
                }),
              },
            );

            if (!pushRes.ok) {
              const { error: failErr } = await supabase
                .from('match_reminder_dispatches')
                .update({ status: 'failed' })
                .eq('id', claim.id);
              failed += 1;
              errors.push({
                match_id: m.id as string,
                step: 'send_push_notification',
                detail: failErr
                  ? `Push endpoint returned HTTP ${pushRes.status}; failed to mark dispatch failed`
                  : `Push endpoint returned HTTP ${pushRes.status}`,
              });
              continue;
            }
          } catch {
            const { error: failErr } = await supabase
              .from('match_reminder_dispatches')
              .update({ status: 'failed' })
              .eq('id', claim.id);
            failed += 1;
            errors.push({
              match_id: m.id as string,
              step: 'send_push_notification',
              detail: failErr
                ? 'Network error calling push endpoint; failed to mark dispatch failed'
                : 'Network error calling push endpoint',
            });
            continue;
          }
        }

        const { error: finalizeErr } = await supabase
          .from('match_reminder_dispatches')
          .update({
            status: 'sent',
            in_app_sent: true,
            sent_at: new Date().toISOString(),
          })
          .eq('id', claim.id);

        if (finalizeErr) {
          failed += 1;
          errors.push({
            match_id: m.id as string,
            step: 'finalize_dispatch',
            detail: 'Failed to finalize reminder dispatch status',
          });
          continue;
        }

        dispatched += 1;
      }

      return jsonResponse(failed > 0 ? 502 : 200, {
        checked: (matches ?? []).length,
        dispatched,
        skipped,
        failed,
        ...(errors.length > 0 ? { errors } : {}),
      });
    } catch {
      return jsonResponse(500, { error: 'Internal server error' });
    }
  });
}
