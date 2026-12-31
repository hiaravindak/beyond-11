// BEYOND 11 – Trusted Server-Side Push Notification Dispatcher (Supabase Edge Function)
//
// Uses Firebase Cloud Messaging (FCM) HTTP v1 API with OAuth2 service-account
// JWT signing via Web Crypto API (no legacy FCM Server Key).
// Supports both direct app/admin PushPayload calls and Supabase Database
// Webhook INSERT envelopes for public.notifications (admin_alert).
//
// Required Supabase Edge Function Secrets:
//   - SUPABASE_URL
//   - SUPABASE_ANON_KEY (for caller JWT verification)
//   - SUPABASE_SERVICE_ROLE_KEY
//   - FCM_SERVICE_ACCOUNT_JSON (Firebase service account JSON string)
//   - Optional: WEBHOOK_AUTH_SECRET (dedicated Bearer secret for DB Webhooks)
//
// Never embed service-account credentials or service-role keys in Flutter,
// and never include secret values in logs or HTTP error responses.

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

export type SupportedNotificationType =
  | 'match_scheduled'
  | 'match_live'
  | 'match_result'
  | 'announcement'
  | 'profile_review'
  | 'admin_alert'
  | 'general';

export interface PushPayload {
  recipient_user_ids?: string[];
  title: string;
  body: string;
  type: SupportedNotificationType;
  reference_id?: string;
  idempotency_key?: string;
}

interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

const SUPPORTED_TYPES = new Set<SupportedNotificationType>([
  'match_scheduled',
  'match_live',
  'match_result',
  'announcement',
  'profile_review',
  'admin_alert',
  'general',
]);

// Note: admin_alert is intentionally omitted so player opt-out preferences
// never suppress critical Super Admin notifications.
const PREFERENCE_COLUMN: Record<string, string> = {
  match_scheduled: 'match_scheduled',
  match_live: 'match_live',
  match_result: 'match_result',
  announcement: 'announcements',
  profile_review: 'profile_updates',
};

const UUID_RE =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

const recentWebhookNotificationIds = new Set<string>();
const MAX_RECENT_WEBHOOK_IDS = 500;

export function isWebhookIdAlreadyProcessed(id: string | undefined): boolean {
  if (!id) return false;
  return recentWebhookNotificationIds.has(id);
}

export function markWebhookIdProcessed(id: string | undefined): void {
  if (!id) return;
  if (recentWebhookNotificationIds.has(id)) return;
  if (recentWebhookNotificationIds.size >= MAX_RECENT_WEBHOOK_IDS) {
    const oldest = recentWebhookNotificationIds.values().next().value;
    if (oldest) recentWebhookNotificationIds.delete(oldest);
  }
  recentWebhookNotificationIds.add(id);
}

function jsonResponse(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

function base64UrlEncode(data: Uint8Array | string): string {
  const bytes =
    typeof data === 'string' ? new TextEncoder().encode(data) : data;
  let binary = '';
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

export function parseAndValidateServiceAccount(
  raw: string,
): ServiceAccount | null {
  try {
    const parsed = JSON.parse(raw) as Partial<ServiceAccount> | null;
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
      return null;
    }
    const projectId =
      typeof parsed.project_id === 'string' ? parsed.project_id.trim() : '';
    const clientEmail =
      typeof parsed.client_email === 'string' ? parsed.client_email.trim() : '';
    const privateKey =
      typeof parsed.private_key === 'string' ? parsed.private_key.trim() : '';

    if (
      !projectId ||
      !clientEmail ||
      !privateKey ||
      !privateKey.includes('-----BEGIN PRIVATE KEY-----') ||
      !privateKey.includes('-----END PRIVATE KEY-----')
    ) {
      return null;
    }
    return {
      project_id: projectId,
      client_email: clientEmail,
      private_key: privateKey,
    };
  } catch {
    return null;
  }
}

export function isWebhookEnvelope(raw: unknown): boolean {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) return false;
  const obj = raw as Record<string, unknown>;
  return 'table' in obj && 'schema' in obj && 'record' in obj;
}

export function parseWebhookToPushPayload(
  raw: unknown,
):
  | { ok: true; value: PushPayload; notificationId?: string }
  | { ok: false; error: string } {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return { ok: false, error: 'Invalid webhook payload' };
  }
  const env = raw as Record<string, unknown>;

  if (env.type !== 'INSERT') {
    return { ok: false, error: 'Unsupported webhook event type' };
  }
  if (env.schema !== 'public' || env.table !== 'notifications') {
    return { ok: false, error: 'Unsupported webhook table or schema' };
  }
  if (
    !env.record ||
    typeof env.record !== 'object' ||
    Array.isArray(env.record)
  ) {
    return { ok: false, error: 'Webhook record object is required' };
  }

  const record = env.record as Record<string, unknown>;
  if (record.type !== 'admin_alert') {
    return { ok: false, error: 'Unsupported webhook notification type' };
  }
  if (
    typeof record.recipient_user_id !== 'string' ||
    !UUID_RE.test(record.recipient_user_id.trim())
  ) {
    return { ok: false, error: 'Invalid recipient_user_id UUID' };
  }
  if (typeof record.title !== 'string' || record.title.trim().length === 0) {
    return { ok: false, error: 'Webhook record.title must be non-empty' };
  }
  if (typeof record.body !== 'string' || record.body.trim().length === 0) {
    return { ok: false, error: 'Webhook record.body must be non-empty' };
  }

  let referenceId: string | undefined;
  if (record.reference_id !== undefined && record.reference_id !== null) {
    if (typeof record.reference_id !== 'string') {
      return { ok: false, error: 'Webhook record.reference_id must be a string' };
    }
    referenceId = record.reference_id.trim();
  }

  const notificationId =
    typeof record.id === 'string' && record.id.trim().length > 0
      ? record.id.trim()
      : undefined;

  return {
    ok: true,
    notificationId,
    value: {
      recipient_user_ids: [record.recipient_user_id.trim()],
      title: record.title.trim(),
      body: record.body.trim(),
      type: 'admin_alert',
      reference_id: referenceId,
      idempotency_key: notificationId ? `webhook:${notificationId}` : undefined,
    },
  };
}

export function validatePayload(
  raw: unknown,
): { ok: true; value: PushPayload } | { ok: false; error: string } {
  if (!raw || typeof raw !== 'object' || Array.isArray(raw)) {
    return { ok: false, error: 'Request body must be a JSON object' };
  }
  const obj = raw as Record<string, unknown>;

  if (typeof obj.title !== 'string' || obj.title.trim().length === 0) {
    return { ok: false, error: 'title must be a non-empty string' };
  }
  if (typeof obj.body !== 'string' || obj.body.trim().length === 0) {
    return { ok: false, error: 'body must be a non-empty string' };
  }
  if (
    typeof obj.type !== 'string' ||
    !SUPPORTED_TYPES.has(obj.type as SupportedNotificationType)
  ) {
    return { ok: false, error: 'Unsupported notification type' };
  }

  let recipientUserIds: string[] | undefined;
  if (obj.recipient_user_ids !== undefined) {
    if (!Array.isArray(obj.recipient_user_ids)) {
      return {
        ok: false,
        error: 'recipient_user_ids must be an array of UUIDs',
      };
    }
    const cleaned: string[] = [];
    for (const item of obj.recipient_user_ids) {
      if (typeof item !== 'string' || !UUID_RE.test(item.trim())) {
        return {
          ok: false,
          error: 'recipient_user_ids contains an invalid UUID',
        };
      }
      cleaned.push(item.trim());
    }
    recipientUserIds = [...new Set(cleaned)];
  }

  // Never allow admin_alert to broadcast to all players.
  if (
    obj.type === 'admin_alert' &&
    (!recipientUserIds || recipientUserIds.length === 0)
  ) {
    return {
      ok: false,
      error: 'admin_alert requires explicit recipient_user_ids',
    };
  }

  let referenceId: string | undefined;
  if (obj.reference_id !== undefined) {
    if (typeof obj.reference_id !== 'string') {
      return { ok: false, error: 'reference_id must be a string' };
    }
    referenceId = obj.reference_id.trim();
  }

  let idempotencyKey: string | undefined;
  if (obj.idempotency_key !== undefined) {
    if (
      typeof obj.idempotency_key !== 'string' ||
      obj.idempotency_key.trim().length === 0 ||
      obj.idempotency_key.trim().length > 200
    ) {
      return {
        ok: false,
        error: 'idempotency_key must be a non-empty string (<= 200 chars)',
      };
    }
    idempotencyKey = obj.idempotency_key.trim();
  }

  return {
    ok: true,
    value: {
      recipient_user_ids: recipientUserIds,
      title: obj.title.trim(),
      body: obj.body.trim(),
      type: obj.type as SupportedNotificationType,
      reference_id: referenceId,
      idempotency_key: idempotencyKey,
    },
  };
}

export function isFcmTokenUnregisteredOrInvalid(errorBody: unknown): boolean {
  if (!errorBody || typeof errorBody !== 'object') return false;
  const errObj = (errorBody as Record<string, unknown>).error;
  if (!errObj || typeof errObj !== 'object') return false;

  const details = (errObj as Record<string, unknown>).details;
  if (Array.isArray(details)) {
    for (const detail of details) {
      if (!detail || typeof detail !== 'object') continue;
      const rec = detail as Record<string, unknown>;
      const typeUrl = typeof rec['@type'] === 'string' ? rec['@type'] : '';
      const errorCode =
        typeof rec.errorCode === 'string' ? rec.errorCode : '';
      if (
        typeUrl.endsWith('google.firebase.fcm.v1.FcmError') &&
        errorCode === 'UNREGISTERED'
      ) {
        return true;
      }
      if (typeUrl.endsWith('google.rpc.BadRequest')) {
        const violations = rec.fieldViolations;
        if (
          Array.isArray(violations) &&
          violations.some(
            (v) =>
              v &&
              typeof v === 'object' &&
              (v as Record<string, unknown>).field === 'message.token',
          )
        ) {
          return true;
        }
      }
    }
  }
  return false;
}

async function getFcmAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const header = base64UrlEncode(JSON.stringify({ alg: 'RS256', typ: 'JWT' }));
  const claim = base64UrlEncode(
    JSON.stringify({
      iss: sa.client_email,
      scope: 'https://www.googleapis.com/auth/firebase.messaging',
      aud: 'https://oauth2.googleapis.com/token',
      iat: now,
      exp: now + 3600,
    }),
  );

  const pemBody = sa.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/g, '')
    .replace(/-----END PRIVATE KEY-----/g, '')
    .replace(/\s+/g, '');
  const keyDer = Uint8Array.from(atob(pemBody), (c) => c.charCodeAt(0));

  const cryptoKey = await crypto.subtle.importKey(
    'pkcs8',
    keyDer.buffer,
    { name: 'RSASSA-PKCS1-v1_5', hash: 'SHA-256' },
    false,
    ['sign'],
  );

  const signingInput = `${header}.${claim}`;
  const signatureBuf = await crypto.subtle.sign(
    'RSASSA-PKCS1-v1_5',
    cryptoKey,
    new TextEncoder().encode(signingInput),
  );
  const jwt = `${signingInput}.${base64UrlEncode(new Uint8Array(signatureBuf))}`;

  const tokenRes = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({
      grant_type: 'urn:ietf:params:oauth:grant-type:jwt-bearer',
      assertion: jwt,
    }),
  });

  if (!tokenRes.ok) {
    throw new Error(`OAuth2 token exchange failed (${tokenRes.status})`);
  }
  const tokenJson = (await tokenRes.json()) as { access_token?: string };
  if (!tokenJson.access_token) {
    throw new Error('OAuth2 token response missing access_token');
  }
  return tokenJson.access_token;
}

export function isTrustedWebhookToken(
  bearerToken: string,
  serviceKey: string,
  webhookSecret: string,
): boolean {
  if (!bearerToken) return false;
  if (serviceKey.length > 0 && bearerToken === serviceKey) return true;
  if (webhookSecret.length > 0 && bearerToken === webhookSecret) return true;
  return false;
}

if (import.meta.main) {
  Deno.serve(async (req) => {
    try {
      if (req.method !== 'POST') {
        return jsonResponse(405, { error: 'Method not allowed' });
      }

      const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
      const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
      const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
      const webhookSecret = Deno.env.get('WEBHOOK_AUTH_SECRET') ?? '';
      const serviceAccountRaw = Deno.env.get('FCM_SERVICE_ACCOUNT_JSON') ?? '';

      if (!supabaseUrl || !serviceKey) {
        return jsonResponse(500, {
          error: 'Supabase server credentials not configured',
        });
      }

      // Verify caller authorization (service-role, configured webhook secret, or Super Admin JWT)
      const authHeader = req.headers.get('Authorization') ?? '';
      const bearerToken = authHeader.replace(/^Bearer\s+/i, '').trim();
      if (!bearerToken) {
        return jsonResponse(401, { error: 'Unauthorized' });
      }

      const isTrustedInternal = isTrustedWebhookToken(
        bearerToken,
        serviceKey,
        webhookSecret,
      );

      if (!isTrustedInternal) {
        const userClient = createClient(supabaseUrl, anonKey || serviceKey, {
          global: { headers: { Authorization: `Bearer ${bearerToken}` } },
        });
        const {
          data: { user },
          error: authErr,
        } = await userClient.auth.getUser();
        if (authErr || !user) {
          return jsonResponse(401, { error: 'Unauthorized' });
        }
        const role = (user.app_metadata as Record<string, unknown> | undefined)
          ?.role;
        if (role !== 'super_admin') {
          return jsonResponse(403, {
            error: 'Forbidden: Super Admin required',
          });
        }
      }

      let rawJson: unknown;
      try {
        rawJson = await req.json();
      } catch {
        return jsonResponse(400, { error: 'Invalid JSON request body' });
      }

      let payload: PushPayload;
      let webhookNotificationId: string | undefined;
      if (isWebhookEnvelope(rawJson)) {
        const parsedWebhook = parseWebhookToPushPayload(rawJson);
        if (!parsedWebhook.ok) {
          return jsonResponse(400, { error: parsedWebhook.error });
        }
        if (isWebhookIdAlreadyProcessed(parsedWebhook.notificationId)) {
          return jsonResponse(200, {
            deduplicated: true,
            targeted: 0,
            sent: 0,
          });
        }
        webhookNotificationId = parsedWebhook.notificationId;
        payload = parsedWebhook.value;
      } else {
        const validated = validatePayload(rawJson);
        if (!validated.ok) {
          return jsonResponse(400, { error: validated.error });
        }
        payload = validated.value;
      }

      const supabase = createClient(supabaseUrl, serviceKey);

      // 1. Fetch active device tokens
      let tokenQuery = supabase
        .from('device_push_tokens')
        .select('id, user_id, token')
        .eq('is_active', true);

      if (
        payload.recipient_user_ids &&
        payload.recipient_user_ids.length > 0
      ) {
        tokenQuery = tokenQuery.in('user_id', payload.recipient_user_ids);
      }

      const { data: tokens, error: tokenErr } = await tokenQuery;
      if (tokenErr) {
        return jsonResponse(500, { error: 'Failed to load device tokens' });
      }

      // 2. Exclude inactive/disabled users so they never receive push notifications
      let allowedTokens = tokens ?? [];
      if (allowedTokens.length > 0) {
        const candidateUserIds = [
          ...new Set(allowedTokens.map((t) => t.user_id)),
        ];
        const { data: activeUsers, error: activeUserErr } = await supabase
          .from('users')
          .select('id')
          .eq('is_active', true)
          .in('id', candidateUserIds);

        if (activeUserErr) {
          return jsonResponse(500, { error: 'Failed to verify active recipients' });
        }

        const activeUserSet = new Set(
          (activeUsers ?? []).map((u: Record<string, unknown>) => u.id as string),
        );
        allowedTokens = allowedTokens.filter((t) => activeUserSet.has(t.user_id));
      }

      // 3. Filter by user notification_preferences (fail-closed; skipped for admin_alert)
      const prefCol = PREFERENCE_COLUMN[payload.type];

      if (prefCol && allowedTokens.length > 0) {
        const userIds = [...new Set(allowedTokens.map((t) => t.user_id))];
        const { data: prefs, error: prefErr } = await supabase
          .from('notification_preferences')
          .select(`user_id, ${prefCol}`)
          .in('user_id', userIds);

        if (prefErr) {
          return jsonResponse(500, {
            error: 'Failed to load notification preferences',
          });
        }

        const optOutUsers = new Set(
          (prefs ?? [])
            .filter((p: Record<string, unknown>) => p[prefCol] === false)
            .map((p: Record<string, unknown>) => p.user_id as string),
        );
        allowedTokens = allowedTokens.filter(
          (t) => !optOutUsers.has(t.user_id),
        );
      }

      // 3. Deliver via FCM HTTP v1 if configured
      if (!serviceAccountRaw) {
        return jsonResponse(200, {
          queued_tokens: allowedTokens.length,
          sent: 0,
          note: 'FCM_SERVICE_ACCOUNT_JSON secret not set; in-app notifications remain active.',
        });
      }

      const sa = parseAndValidateServiceAccount(serviceAccountRaw);
      if (!sa) {
        return jsonResponse(500, {
          error: 'FCM service account configuration is invalid',
        });
      }

      let accessToken: string;
      try {
        accessToken = await getFcmAccessToken(sa);
      } catch {
        return jsonResponse(502, {
          error: 'Push provider authentication failed',
        });
      }

      const fcmEndpoint = `https://fcm.googleapis.com/v1/projects/${encodeURIComponent(sa.project_id)}/messages:send`;
      const idempotencyKey = payload.idempotency_key;

      let sent = 0;
      let skipped = 0;
      let transientFailures = 0;
      const invalidTokenIds: string[] = [];

      async function recordDeviceAttemptStatus(
        deviceTokenId: string,
        status: 'sent' | 'failed' | 'unregistered',
      ): Promise<boolean> {
        if (!idempotencyKey) return true;
        const { error: updateErr } = await supabase
          .from('push_delivery_attempts')
          .update({
            status,
            updated_at: new Date().toISOString(),
          })
          .eq('idempotency_key', idempotencyKey)
          .eq('device_token_id', deviceTokenId);
        return !updateErr;
      }

      for (const row of allowedTokens) {
        if (idempotencyKey) {
          const { data: claimed, error: claimErr } = await supabase.rpc(
            'claim_push_delivery_attempt',
            {
              p_idempotency_key: idempotencyKey,
              p_device_token_id: row.id,
            },
          );
          if (claimErr) {
            transientFailures += 1;
            continue;
          }
          if (claimed !== true) {
            skipped += 1;
            continue;
          }
        }

        try {
          const res = await fetch(fcmEndpoint, {
            method: 'POST',
            headers: {
              Authorization: `Bearer ${accessToken}`,
              'Content-Type': 'application/json',
            },
            body: JSON.stringify({
              message: {
                token: row.token,
                notification: {
                  title: payload.title,
                  body: payload.body,
                },
                data: {
                  type: payload.type,
                  reference_id: payload.reference_id ?? '',
                  click_action: 'FLUTTER_NOTIFICATION_CLICK',
                },
                android: {
                  priority: 'HIGH',
                  notification: {
                    channel_id: 'beyond11_team_updates',
                  },
                },
              },
            }),
          });
          if (res.ok) {
            const persisted = await recordDeviceAttemptStatus(row.id, 'sent');
            if (persisted) {
              sent += 1;
            } else {
              transientFailures += 1;
            }
          } else {
            const errBody = await res.json().catch(() => null);
            if (isFcmTokenUnregisteredOrInvalid(errBody)) {
              invalidTokenIds.push(row.id);
              const persisted = await recordDeviceAttemptStatus(
                row.id,
                'unregistered',
              );
              if (!persisted) {
                transientFailures += 1;
              }
            } else {
              transientFailures += 1;
              await recordDeviceAttemptStatus(row.id, 'failed');
            }
          }
        } catch {
          transientFailures += 1;
          await recordDeviceAttemptStatus(row.id, 'failed');
        }
      }

      if (invalidTokenIds.length > 0) {
        await supabase
          .from('device_push_tokens')
          .update({ is_active: false })
          .in('id', invalidTokenIds);
      }

      // Return 502 if any device failed transiently (when idempotency_key is
      // active so callers retry only failed devices) or if all active tokens
      // failed transiently.
      if (
        (idempotencyKey && transientFailures > 0) ||
        (allowedTokens.length > 0 &&
          sent === 0 &&
          skipped === 0 &&
          invalidTokenIds.length === 0)
      ) {
        return jsonResponse(502, {
          error: 'Push delivery failed for one or more target tokens',
          targeted: allowedTokens.length,
          sent,
          skipped,
          failed: transientFailures,
          deactivated_tokens: invalidTokenIds.length,
        });
      }

      markWebhookIdProcessed(webhookNotificationId);

      return jsonResponse(200, {
        targeted: allowedTokens.length,
        sent,
        skipped,
        deactivated_tokens: invalidTokenIds.length,
      });
    } catch {
      return jsonResponse(500, { error: 'Internal server error' });
    }
  });
}
