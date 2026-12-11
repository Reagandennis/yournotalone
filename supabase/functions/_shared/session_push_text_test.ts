// deno test supabase/functions/_shared/session_push_text_test.ts
import { assert, assertEquals, assertFalse } from 'jsr:@std/assert@1';
import strings from './session_push_strings.json' with { type: 'json' };
import {
  apnsPayload,
  collapseIdFor,
  describeSessionPush,
  formatDateTime,
  formatMessage,
  formatPrice,
  formatTime,
  type Language,
  languageOf,
  type SessionData,
  staleAt,
  zoneOf,
} from './session_push_text.ts';

const S = strings as unknown as Record<Language, Record<string, string>>;

// Tuesday 15 December 2026, 12:00 UTC: 15:00 in Nairobi, 13:00 in Paris.
const START = '2026-12-15T12:00:00Z';
const NOW = new Date('2026-12-11T09:00:00Z');
const NAIROBI = 'Africa/Nairobi';

function session(over: Partial<SessionData> = {}): SessionData {
  return {
    request_id: '6f1c2b8e-0000-4000-8000-000000000001',
    role: 'client',
    scheduled_at: START,
    duration_minutes: 50,
    topic: 'Grief & loss',
    payment_status: 'paid',
    price_cents: 2000,
    currency: 'USD',
    counterpart: 'Dr Amina Otieno',
    ...over,
  };
}

const KINDS = [
  'session_booked',
  'session_changed',
  'session_cancelled',
  'session_missed',
  'session_reminder',
  'something_new',
];

Deno.test('English: booked and paid, in the phone’s time zone', () => {
  const text = describeSessionPush('session_booked', session(), NOW, 'en-GB', NAIROBI)!;
  assertEquals(text.title, "You're matched with Dr Amina Otieno");
  assertEquals(text.body, "Tue 15 Dec, 15:00 · 50 min. You're all set.");
});

Deno.test('English: unpaid shows the price in its currency', () => {
  const text = describeSessionPush(
    'session_booked',
    session({ payment_status: 'unpaid', price_cents: 260000, currency: 'KES' }),
    NOW,
    'en',
    NAIROBI,
  )!;
  assertEquals(
    text.body,
    'Tue 15 Dec, 15:00 · 50 min. Pay Ksh 2,600 in the app to confirm your place.',
  );
});

Deno.test('English times are not zero-padded, like the app', () => {
  const at = new Date('2026-12-15T06:05:00Z');
  assertEquals(formatTime(at, 'en', NAIROBI), '9:05');
  assertEquals(formatDateTime(at, 'en', NAIROBI), 'Tue 15 Dec, 9:05');
  // Midnight is 0:00, never 24:00.
  assertEquals(formatTime(new Date('2026-12-15T21:00:00Z'), 'en', NAIROBI), '0:00');
});

Deno.test('Other languages: their own date words and a 24-hour clock', () => {
  const text = describeSessionPush('session_booked', session(), NOW, 'fr-FR', 'Europe/Paris')!;
  assertEquals(text.title, S.fr.notificationMatchedTitle.replace('{who}', 'Dr Amina Otieno'));
  assert(text.body.includes('13:00'), text.body);
  assert(text.body.includes('déc'), text.body);
  assertEquals(formatTime(new Date('2026-12-15T06:05:00Z'), 'de', 'Europe/Berlin'), '07:05');
});

Deno.test('The topic never reaches the lock screen', () => {
  for (const language of ['en', 'fr', 'de', 'es', 'zh']) {
    for (const kind of KINDS) {
      for (const role of ['client', 'therapist']) {
        const text = describeSessionPush(kind, session({ role }), NOW, language, NAIROBI)!;
        assertFalse(`${text.title} ${text.body}`.includes('Grief'), `${language} ${kind}`);
      }
    }
  }
});

Deno.test('Every kind renders in every language with nothing left unfilled', () => {
  for (const language of ['en', 'fr', 'de', 'es', 'zh']) {
    for (const kind of KINDS) {
      for (const role of ['client', 'therapist']) {
        for (const payment_status of ['paid', 'unpaid']) {
          for (const scheduled_at of [START, null]) {
            const text = describeSessionPush(
              kind,
              session({ role, payment_status, scheduled_at }),
              NOW,
              language,
              NAIROBI,
            )!;
            const all = `${text.title}\n${text.body}`;
            assert(text.title.trim() && text.body.trim(), `${language} ${kind} empty`);
            assertFalse(/[{}]/.test(all), `${language} ${kind} ${role}: ${all}`);
          }
        }
      }
    }
  }
});

Deno.test('Reminders count down the minutes, with each language’s plurals', () => {
  const start = new Date(START).getTime();
  const at = (ms: number) => new Date(start - ms);
  const client = (now: Date, locale = 'en') =>
    describeSessionPush('session_reminder', session(), now, locale, NAIROBI)!;
  assertEquals(client(at(10 * 60_000)).title, 'Your session starts in 10 minutes');
  assertEquals(client(at(30_000)).title, 'Your session starts in 1 minute');
  assertEquals(client(at(-5 * 60_000)).title, 'Your session is starting now');
  assertEquals(client(at(10 * 60_000)).body, 'With Dr Amina Otieno at 15:00. Open the app to join.');
  // French has no =1 case: 1 is its "one" category.
  assertEquals(client(at(30_000), 'fr').title, 'Ta séance commence dans 1 minute');
  const therapist = describeSessionPush(
    'session_reminder',
    session({ role: 'therapist', counterpart: 'Wanjiru', payment_status: 'unpaid' }),
    at(10 * 60_000),
    'en',
    NAIROBI,
  )!;
  assertEquals(therapist.title, 'Session with Wanjiru starts in 10 minutes');
  assertEquals(therapist.body, "Starts at 15:00. The client hasn't paid yet.");
});

Deno.test('No time yet, no name: the app’s fallbacks', () => {
  const booked = describeSessionPush(
    'session_booked',
    session({ scheduled_at: null, counterpart: null }),
    NOW,
    'en',
    NAIROBI,
  )!;
  assertEquals(booked.title, "You're matched with your therapist");
  assertEquals(booked.body, "the booked time · 50 min. You're all set.");
  const reminder = describeSessionPush(
    'session_reminder',
    session({ role: 'therapist', scheduled_at: null, counterpart: '  ' }),
    NOW,
    'en',
    NAIROBI,
  )!;
  assertEquals(reminder.title, 'Session with your client starts in 10 minutes');
  assertEquals(reminder.body, 'Starts. Open My sessions to join.');
});

Deno.test('Unknown news gets the generic words', () => {
  const text = describeSessionPush('something_new', session(), NOW, 'en', NAIROBI)!;
  assertEquals(text, { title: 'Therapy session update', body: 'Open the app for details.' });
});

Deno.test('Stale news is not sent', () => {
  const start = new Date(START).getTime();
  const after = (minutes: number) => new Date(start + minutes * 60_000);
  assert(describeSessionPush('session_reminder', session(), after(14), 'en', NAIROBI));
  assertEquals(describeSessionPush('session_reminder', session(), after(16), 'en', NAIROBI), null);
  assert(describeSessionPush('session_changed', session(), after(109), 'en', NAIROBI));
  assertEquals(describeSessionPush('session_changed', session(), after(111), 'en', NAIROBI), null);
  assertEquals(staleAt('session_booked', session({ scheduled_at: null })), null);
  assertEquals(staleAt('session_reminder', session())?.toISOString(), '2026-12-15T12:15:00.000Z');
});

Deno.test('Languages and zones the phone registers', () => {
  assertEquals(languageOf('zh-Hans'), 'zh');
  assertEquals(languageOf('zh_Hant_TW'), 'zh');
  assertEquals(languageOf('de_DE'), 'de');
  assertEquals(languageOf('pt-BR'), 'en');
  assertEquals(languageOf(null), 'en');
  assertEquals(zoneOf('Africa/Nairobi'), 'Africa/Nairobi');
  assertEquals(zoneOf('Mars/Olympus_Mons'), 'UTC');
  assertEquals(zoneOf(''), 'UTC');
});

Deno.test('Prices as the app writes them', () => {
  assertEquals(formatPrice(2000), '$20');
  assertEquals(formatPrice(2050, 'usd'), '$20.50');
  assertEquals(formatPrice(260000, 'KES'), 'Ksh 2,600');
  assertEquals(formatPrice(3000, 'CHF'), 'CHF 30');
  assertEquals(formatPrice(-500, 'GBP'), '-£5');
  assertEquals(formatPrice(123456789, 'NGN'), '₦1,234,567.89');
});

Deno.test('ICU: exact cases before plural categories, select falls back to other', () => {
  const plural = '{n, plural, =0{none} =1{exactly one} one{one-ish} other{{n} things}}';
  assertEquals(formatMessage(plural, { n: 0 }, 'en'), 'none');
  assertEquals(formatMessage(plural, { n: 1 }, 'en'), 'exactly one');
  assertEquals(formatMessage(plural, { n: 7 }, 'en'), '7 things');
  assertEquals(formatMessage('{x, select, yes{Y {who}} other{N}}', { x: 'yes', who: 'A' }, 'en'), 'Y A');
  assertEquals(formatMessage('{x, select, yes{Y} other{N}}', { x: 'maybe' }, 'en'), 'N');
  assertEquals(formatMessage("didn't {a}", { a: 'go' }, 'en'), "didn't go");
});

Deno.test('APNs body: what flutter_local_notifications treats as its own', () => {
  const body = apnsPayload(42, 'therapist', { title: 'T', body: 'B' });
  assertEquals(body, {
    aps: { alert: { title: 'T', body: 'B' }, sound: 'default', 'thread-id': 'therapy-sessions' },
    NotificationId: 42,
    presentAlert: true,
    presentSound: true,
    presentBadge: false,
    presentBanner: true,
    presentList: true,
    payload: 'therapist',
  });
  assertEquals(apnsPayload(1, undefined, { title: '', body: '' }).payload, 'client');
  assertEquals(collapseIdFor('session_reminder', session()), 'r-6f1c2b8e-0000-4000-8000-000000000001');
  assertEquals(collapseIdFor('session_changed', session()), 's-6f1c2b8e-0000-4000-8000-000000000001');
  assertEquals(collapseIdFor('session_changed', session({ request_id: undefined })), undefined);
});
