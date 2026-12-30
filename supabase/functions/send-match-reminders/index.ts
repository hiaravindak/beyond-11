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

      for (const m of matches ?? []) {
        const matchDate = new Date(m.match_date as string);
        if (Number.isNaN(matchDate.getTime())) continue;

        const computed = computeIstReminderKind(now, matchDate);
        if (!computed) continue;

        const { data: existing } = await supabase
          .from('match_reminder_dispatches')
          .select('id')
          .eq('match_id', m.id)
          .eq('reminder_kind', computed.kind)
          .eq('scheduled_for_ist', computed.matchDateIst)
          .maybeSingle();

        if (existing) {
          skipped += 1;
          continue;
        }

        const label =
          computed.kind === '2_days' ? 'In 2 Days' : 'Tomorrow';
        const title = `Match Reminder (${label}): BEYOND 11 vs ${m.opponent}`;
        const whenIst = IST_TIME_FMT.format(matchDate);
        const body = `${m.title} at ${m.venue} on ${whenIst} IST.`;

        if (recipientIds.length > 0) {
          const rows = recipientIds.map((uid) => ({
            recipient_user_id: uid,
            title,
            body,
            type: 'match_scheduled',
            reference_id: m.id as string,
            is_read: false,
          }));
          await supabase.from('notifications').insert(rows);

          await fetch(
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
              }),
            },
          ).catch(() => null);
        }

        await supabase.from('match_reminder_dispatches').insert({
          match_id: m.id,
          reminder_kind: computed.kind,
          scheduled_for_ist: computed.matchDateIst,
        });

        dispatched += 1;
      }

      return jsonResponse(200, {
        checked: (matches ?? []).length,
        dispatched,
        skipped,
      });
    } catch {
      return jsonResponse(500, { error: 'Internal server error' });
    }
  });
}
