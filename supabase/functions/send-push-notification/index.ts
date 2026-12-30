// BEYOND 11 – Trusted Server-Side Push Notification Dispatcher (Supabase Edge Function)
//
// Secrets are read strictly from Supabase Edge Function environment variables:
//   - SUPABASE_URL
//   - SUPABASE_SERVICE_ROLE_KEY
//   - FCM_PROJECT_ID
//   - FCM_SERVER_KEY (or OAuth2 service account via FCM_SERVICE_ACCOUNT_JSON)
//
// Never embed push provider secrets or service-role keys in the Flutter app.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

interface PushPayload {
  recipient_user_ids?: string[]; // empty/omitted => broadcast to active team members
  title: string;
  body: string;
  type:
    | 'match_scheduled'
    | 'match_live'
    | 'match_result'
    | 'announcement'
    | 'profile_review'
    | 'general';
  reference_id?: string;
}

const PREFERENCE_COLUMN: Record<string, string> = {
  match_scheduled: 'match_scheduled',
  match_live: 'match_live',
  match_result: 'match_result',
  announcement: 'announcements',
  profile_review: 'profile_updates',
};

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response(JSON.stringify({ error: 'Method not allowed' }), {
      status: 405,
    });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const fcmServerKey = Deno.env.get('FCM_SERVER_KEY') ?? '';

  if (!supabaseUrl || !serviceKey) {
    return new Response(
      JSON.stringify({ error: 'Supabase server credentials not configured' }),
      { status: 500 },
    );
  }

  const payload = (await req.json()) as PushPayload;
  if (!payload.title || !payload.body) {
    return new Response(JSON.stringify({ error: 'title and body required' }), {
      status: 400,
    });
  }

  const supabase = createClient(supabaseUrl, serviceKey);

  // 1. Fetch active device tokens
  let tokenQuery = supabase
    .from('device_push_tokens')
    .select('user_id, token')
    .eq('is_active', true);

  if (payload.recipient_user_ids && payload.recipient_user_ids.length > 0) {
    tokenQuery = tokenQuery.in('user_id', payload.recipient_user_ids);
  }

  const { data: tokens, error: tokenErr } = await tokenQuery;
  if (tokenErr) {
    return new Response(JSON.stringify({ error: tokenErr.message }), {
      status: 500,
    });
  }

  // 2. Filter by user notification_preferences
  const prefCol = PREFERENCE_COLUMN[payload.type];
  let allowedTokens = tokens ?? [];

  if (prefCol && allowedTokens.length > 0) {
    const userIds = [...new Set(allowedTokens.map((t) => t.user_id))];
    const { data: prefs } = await supabase
      .from('notification_preferences')
      .select(`user_id, ${prefCol}`)
      .in('user_id', userIds);

    const optOutUsers = new Set(
      (prefs ?? [])
        .filter((p: Record<string, unknown>) => p[prefCol] === false)
        .map((p: Record<string, unknown>) => p.user_id as string),
    );
    allowedTokens = allowedTokens.filter((t) => !optOutUsers.has(t.user_id));
  }

  // 3. Deliver via FCM if configured
  if (!fcmServerKey) {
    return new Response(
      JSON.stringify({
        queued_tokens: allowedTokens.length,
        sent: 0,
        note: 'FCM_SERVER_KEY secret not set; in-app notifications remain active.',
      }),
      { status: 200 },
    );
  }

  let sent = 0;
  for (const row of allowedTokens) {
    const res = await fetch('https://fcm.googleapis.com/fcm/send', {
      method: 'POST',
      headers: {
        Authorization: `key=${fcmServerKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        to: row.token,
        notification: {
          title: payload.title,
          body: payload.body,
          android_channel_id: 'beyond11_team_updates',
        },
        data: {
          type: payload.type,
          reference_id: payload.reference_id ?? '',
          click_action: 'FLUTTER_NOTIFICATION_CLICK',
        },
      }),
    });
    if (res.ok) sent += 1;
  }

  return new Response(
    JSON.stringify({ targeted: allowedTokens.length, sent }),
    { status: 200 },
  );
});
