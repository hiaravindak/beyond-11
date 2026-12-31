import {
  isFcmTokenUnregisteredOrInvalid,
  isTrustedWebhookToken,
  isWebhookEnvelope,
  isWebhookIdAlreadyProcessed,
  markWebhookIdProcessed,
  parseWebhookToPushPayload,
  validatePayload,
} from './index.ts';

Deno.test('valid admin_alert webhook converts to targeted PushPayload', () => {
  const webhook = {
    type: 'INSERT',
    table: 'notifications',
    schema: 'public',
    record: {
      id: '11111111-1111-1111-1111-111111111111',
      recipient_user_id: '22222222-2222-2222-2222-222222222222',
      title: 'New Profile Edit Request',
      body: 'NAVEE submitted profile changes for your review.',
      type: 'admin_alert',
      reference_id: '33333333-3333-3333-3333-333333333333',
    },
    old_record: null,
  };

  if (!isWebhookEnvelope(webhook)) {
    throw new Error('Expected webhook envelope');
  }
  const parsed = parseWebhookToPushPayload(webhook);
  if (!parsed.ok) {
    throw new Error(`Expected valid webhook, got ${parsed.error}`);
  }
  if (
    parsed.value.recipient_user_ids?.length !== 1 ||
    parsed.value.recipient_user_ids[0] !==
      '22222222-2222-2222-2222-222222222222' ||
    parsed.value.type !== 'admin_alert'
  ) {
    throw new Error('Unexpected converted PushPayload');
  }
});

Deno.test('rejects wrong table, wrong event, and non-admin_alert webhook', () => {
  const wrongEvent = parseWebhookToPushPayload({
    type: 'UPDATE',
    table: 'notifications',
    schema: 'public',
    record: {
      recipient_user_id: '22222222-2222-2222-2222-222222222222',
      title: 'T',
      body: 'B',
      type: 'admin_alert',
    },
  });
  if (wrongEvent.ok) throw new Error('Should reject UPDATE event');

  const wrongTable = parseWebhookToPushPayload({
    type: 'INSERT',
    table: 'matches',
    schema: 'public',
    record: {
      recipient_user_id: '22222222-2222-2222-2222-222222222222',
      title: 'T',
      body: 'B',
      type: 'admin_alert',
    },
  });
  if (wrongTable.ok) throw new Error('Should reject non-notifications table');

  const nonAdminAlert = parseWebhookToPushPayload({
    type: 'INSERT',
    table: 'notifications',
    schema: 'public',
    record: {
      recipient_user_id: '22222222-2222-2222-2222-222222222222',
      title: 'T',
      body: 'B',
      type: 'announcement',
    },
  });
  if (nonAdminAlert.ok) throw new Error('Should reject non-admin_alert type');
});

Deno.test('rejects invalid recipient_user_id UUID in webhook', () => {
  const badUuid = parseWebhookToPushPayload({
    type: 'INSERT',
    table: 'notifications',
    schema: 'public',
    record: {
      recipient_user_id: 'not-a-uuid',
      title: 'T',
      body: 'B',
      type: 'admin_alert',
    },
  });
  if (badUuid.ok) throw new Error('Should reject invalid UUID');
});

Deno.test('preserves existing PushPayload compatibility and blocks broadcast admin_alert', () => {
  const ann = validatePayload({
    type: 'announcement',
    title: 'Practice',
    body: 'Net session at 6 AM',
    reference_id: 'ann_1',
  });
  if (!ann.ok) throw new Error('Existing announcement payload should succeed');

  const broadcastAdmin = validatePayload({
    type: 'admin_alert',
    title: 'Alert',
    body: 'Missing recipient',
  });
  if (broadcastAdmin.ok) {
    throw new Error('admin_alert without recipient_user_ids must be rejected');
  }

  if (
    !isFcmTokenUnregisteredOrInvalid({
      error: {
        code: 404,
        details: [
          {
            '@type': 'type.googleapis.com/google.firebase.fcm.v1.FcmError',
            errorCode: 'UNREGISTERED',
          },
        ],
      },
    })
  ) {
    throw new Error('Expected UNREGISTERED FcmError to be detected');
  }
});

Deno.test('rejects unauthorized webhook tokens and accepts trusted tokens', () => {
  if (isTrustedWebhookToken('', 'srv-key', 'wh-secret')) {
    throw new Error('Empty bearer token must be rejected');
  }
  if (isTrustedWebhookToken('wrong-token', 'srv-key', 'wh-secret')) {
    throw new Error('Mismatched bearer token must be rejected');
  }
  if (isTrustedWebhookToken('', '', '')) {
    throw new Error('Empty secrets must not match empty token');
  }
  if (!isTrustedWebhookToken('wh-secret', 'srv-key', 'wh-secret')) {
    throw new Error('Configured webhook secret should be accepted');
  }
  if (!isTrustedWebhookToken('srv-key', 'srv-key', '')) {
    throw new Error('Service role key should be accepted');
  }
});

Deno.test('webhook deduplication only suppresses after successful processing', () => {
  const id = '99999999-9999-9999-9999-999999999999';
  if (isWebhookIdAlreadyProcessed(id)) {
    throw new Error('Unprocessed webhook ID must not be marked as seen');
  }
  markWebhookIdProcessed(id);
  if (!isWebhookIdAlreadyProcessed(id)) {
    throw new Error('Processed webhook ID should be deduplicated on retry');
  }
});

Deno.test('validates optional idempotency_key cleanly without breaking legacy payloads', () => {
  const withKey = validatePayload({
    type: 'match_scheduled',
    title: 'Match Reminder',
    body: 'Tomorrow at 7 AM',
    reference_id: 'match_1',
    idempotency_key: '  reminder:match_1:1_day:2027-01-01  ',
  });
  if (!withKey.ok || withKey.value.idempotency_key !== 'reminder:match_1:1_day:2027-01-01') {
    throw new Error('Expected trimmed idempotency_key');
  }

  const emptyKey = validatePayload({
    type: 'match_scheduled',
    title: 'Match Reminder',
    body: 'Tomorrow at 7 AM',
    idempotency_key: '   ',
  });
  if (emptyKey.ok) {
    throw new Error('Empty idempotency_key must be rejected');
  }
});
