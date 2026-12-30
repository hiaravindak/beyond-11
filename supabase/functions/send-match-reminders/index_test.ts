import {
  computeIstReminderKind,
  isTrustedReminderToken,
} from './index.ts';

Deno.test('computeIstReminderKind detects 2_days and 1_day in Asia/Kolkata', () => {
  // 2026-12-30 19:00 UTC = 2026-12-31 00:30 IST
  const nowUtc = new Date('2026-12-30T19:00:00Z');

  // Match on 2027-01-02 09:00 IST (03:30 UTC) -> 2 days after 2026-12-31
  const twoDays = computeIstReminderKind(
    nowUtc,
    new Date('2027-01-02T03:30:00Z'),
  );
  if (twoDays?.kind !== '2_days' || twoDays.matchDateIst !== '2027-01-02') {
    throw new Error(`Expected 2_days on 2027-01-02, got ${JSON.stringify(twoDays)}`);
  }

  // Match on 2027-01-01 14:00 IST (08:30 UTC) -> 1 day after 2026-12-31
  const oneDay = computeIstReminderKind(
    nowUtc,
    new Date('2027-01-01T08:30:00Z'),
  );
  if (oneDay?.kind !== '1_day' || oneDay.matchDateIst !== '2027-01-01') {
    throw new Error(`Expected 1_day on 2027-01-01, got ${JSON.stringify(oneDay)}`);
  }

  // Match already started -> null
  if (computeIstReminderKind(nowUtc, new Date('2026-12-30T18:00:00Z')) !== null) {
    throw new Error('Past match must not trigger reminder');
  }

  // Match 3 days away -> null
  if (computeIstReminderKind(nowUtc, new Date('2027-01-03T08:30:00Z')) !== null) {
    throw new Error('Match 3 days away must not trigger reminder');
  }
});

Deno.test('isTrustedReminderToken rejects unauthorized callers', () => {
  if (isTrustedReminderToken('', 'srv', 'sec')) {
    throw new Error('Empty token must be rejected');
  }
  if (isTrustedReminderToken('bad', 'srv', 'sec')) {
    throw new Error('Wrong token must be rejected');
  }
  if (!isTrustedReminderToken('sec', 'srv', 'sec')) {
    throw new Error('Valid webhook secret must be accepted');
  }
});
