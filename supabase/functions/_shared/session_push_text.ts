// The words of an iPhone push about a therapy session (docs/IOS_PUSH.md).
//
// The app writes these words itself when it collects news
// (describeSessionNotification in lib/notifications/session_notifications.dart):
// on the phone, in its own language and time zone. A push is written here
// instead, before the phone has the news, so this mirrors that function
// rule for rule, with the app's own strings (session_push_strings.json,
// generated from lib/l10n by tools/push_strings.py) in the language and
// time zone the phone registered (set_notification_device_push, 0041).
//
// What a session is about (its topic) is never part of it: a notification
// sits on the lock screen where anyone holding the phone can read it.
//
// No Deno APIs here, so it can be tested anywhere.

import strings from './session_push_strings.json' with { type: 'json' };

export type Language = 'en' | 'fr' | 'de' | 'es' | 'zh';
type Strings = Record<string, string>;
const TABLE = strings as unknown as Record<Language, Strings>;

export interface SessionData {
  request_id?: string;
  role?: string;
  scheduled_at?: string | null;
  duration_minutes?: number | null;
  payment_status?: string | null;
  price_cents?: number | null;
  currency?: string | null;
  counterpart?: string | null;
  [key: string]: unknown;
}

// ── Language and time zone ─────────────────────────────────────────────

// The app's language for a registered locale ('fr-FR', 'zh-Hans', 'zh_TW'):
// any Chinese is Simplified, as in the app; anything else not offered is
// English.
export function languageOf(locale: string | null | undefined): Language {
  const code = (locale ?? '').trim().split(/[-_]/)[0].toLowerCase();
  return code === 'fr' || code === 'de' || code === 'es' || code === 'zh' ? code : 'en';
}

// The registered IANA zone if this runtime knows it, else UTC.
export function zoneOf(timeZone: string | null | undefined): string {
  const zone = (timeZone ?? '').trim();
  if (!zone) return 'UTC';
  try {
    new Intl.DateTimeFormat('en-US', { timeZone: zone }).format(0);
    return zone;
  } catch {
    return 'UTC';
  }
}

// ── Messages (the slice of ICU the ARB strings use) ───────────────────

type Node =
  | { t: 'text'; v: string }
  | { t: 'arg'; name: string }
  | { t: 'plural' | 'select'; name: string; options: Map<string, Node[]> };

function parse(message: string): Node[] {
  let i = 0;
  // Parses until an unmatched '}' (inside a branch) or the end.
  function nodes(): Node[] {
    const out: Node[] = [];
    let text = '';
    while (i < message.length && message[i] !== '}') {
      if (message[i] === '{') {
        if (text) out.push({ t: 'text', v: text });
        text = '';
        i++;
        out.push(argument());
      } else {
        text += message[i++];
      }
    }
    if (text) out.push({ t: 'text', v: text });
    return out;
  }
  function word(): string {
    while (message[i] === ' ') i++;
    let w = '';
    while (i < message.length && !',{} '.includes(message[i])) w += message[i++];
    while (message[i] === ' ') i++;
    return w;
  }
  function argument(): Node {
    const name = word();
    if (message[i] === '}') {
      i++;
      return { t: 'arg', name };
    }
    i++; // ','
    const type = word();
    if (type !== 'plural' && type !== 'select') {
      throw new Error(`Unsupported message type: ${type}`);
    }
    i++; // ','
    const options = new Map<string, Node[]>();
    for (;;) {
      while (message[i] === ' ') i++;
      if (message[i] === '}' || i >= message.length) break;
      const selector = word();
      if (message[i] !== '{') throw new Error(`Expected a branch after ${selector}`);
      i++;
      options.set(selector, nodes());
      i++; // the branch's '}'
    }
    i++; // the argument's '}'
    return { t: type, name, options };
  }
  return nodes();
}

const parsed = new Map<string, Node[]>();

// Formats one ARB message with [args], the way the app's generated
// AppLocalizations do: an exact `=n` plural case first, then the
// language's plural category, then `other`.
export function formatMessage(
  message: string,
  args: Record<string, string | number>,
  language: Language,
): string {
  let tree = parsed.get(message);
  if (!tree) parsed.set(message, (tree = parse(message)));
  const rules = new Intl.PluralRules(language);
  const render = (list: Node[]): string =>
    list
      .map((node) => {
        if (node.t === 'text') return node.v;
        const value = args[node.name];
        if (node.t === 'arg') return value === undefined ? '' : String(value);
        if (node.t === 'plural') {
          const n = Number(value);
          const branch = node.options.get(`=${n}`) ??
            node.options.get(rules.select(n)) ??
            node.options.get('other') ??
            [];
          return render(branch);
        }
        return render(node.options.get(String(value)) ?? node.options.get('other') ?? []);
      })
      .join('');
  return render(tree);
}

// ── Dates, times and prices, as lib/therapy/session_format.dart ───────

const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const WEEKDAYS: Record<string, string> = {
  Mon: 'Mon', Tue: 'Tue', Wed: 'Wed', Thu: 'Thu', Fri: 'Fri', Sat: 'Sat', Sun: 'Sun',
};

function wallClock(at: Date, timeZone: string) {
  const parts = new Intl.DateTimeFormat('en-US', {
    timeZone,
    weekday: 'short',
    month: 'numeric',
    day: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(at);
  const get = (type: string) => parts.find((p) => p.type === type)?.value ?? '';
  return {
    weekday: WEEKDAYS[get('weekday')] ?? get('weekday'),
    month: Number(get('month')),
    day: Number(get('day')),
    // Some runtimes say 24 for midnight even in h23.
    hour: Number(get('hour')) % 24,
    minute: get('minute').padStart(2, '0'),
  };
}

// "9:05" in English; the language's own 24-hour form ("09:05") otherwise.
export function formatTime(at: Date, language: Language, timeZone: string): string {
  if (language === 'en') {
    const t = wallClock(at, timeZone);
    return `${t.hour}:${t.minute}`;
  }
  return new Intl.DateTimeFormat(language, {
    timeZone,
    hour: '2-digit',
    minute: '2-digit',
    hourCycle: 'h23',
  }).format(at);
}

// "Tue 3 Dec, 15:00" in English; "mar. 3 déc., 15:00", "Di., 3. Dez., 15:00",
// "12月3日周二, 15:00" and so on otherwise (DateFormat.MMMEd + Hm in the app).
export function formatDateTime(at: Date, language: Language, timeZone: string): string {
  if (language === 'en') {
    const t = wallClock(at, timeZone);
    return `${t.weekday} ${t.day} ${MONTHS[t.month - 1]}, ${formatTime(at, language, timeZone)}`;
  }
  const date = new Intl.DateTimeFormat(language, {
    timeZone,
    weekday: 'short',
    day: 'numeric',
    month: 'short',
  }).format(at);
  return `${date}, ${formatTime(at, language, timeZone)}`;
}

// formatPrice in lib/therapy/therapy_repository.dart: "$20", "Ksh 2,600",
// "$20.50", "CHF 30".
export function formatPrice(cents: number, currency = 'USD'): string {
  const code = currency.trim().toUpperCase();
  const symbols: Record<string, string> = {
    USD: '$', GBP: '£', EUR: '€', KES: 'Ksh ', UGX: 'USh ', TZS: 'TSh ',
    NGN: '₦', ZAR: 'R', CAD: 'CA$', AUD: 'A$',
  };
  const symbol = symbols[code] ?? `${code} `;
  const abs = Math.abs(Math.trunc(cents));
  const whole = String(Math.trunc(abs / 100)).replace(/\B(?=(\d{3})+$)/g, ',');
  const fraction = abs % 100;
  const amount = fraction === 0 ? whole : `${whole}.${String(fraction).padStart(2, '0')}`;
  return `${cents < 0 ? '-' : ''}${symbol}${amount}`;
}

// ── The notification ──────────────────────────────────────────────────

// When news stops being worth showing (isStaleSessionNotification in the
// app): a reminder once the session is a quarter of an hour in, anything
// else an hour after it ended. Null when it has no time.
export function staleAt(kind: string, data: SessionData): Date | null {
  if (!data.scheduled_at) return null;
  const start = new Date(data.scheduled_at).getTime();
  if (Number.isNaN(start)) return null;
  if (kind === 'session_reminder') return new Date(start + 15 * 60_000);
  const minutes = Number(data.duration_minutes ?? 50) || 50;
  return new Date(start + (minutes + 60) * 60_000);
}

export function isStale(kind: string, data: SessionData, now: Date): boolean {
  const at = staleAt(kind, data);
  return at !== null && now.getTime() > at.getTime();
}

// The title and body for one phone, or null when the news is stale.
export function describeSessionPush(
  kind: string,
  data: SessionData,
  now: Date,
  locale: string | null | undefined,
  timeZone: string | null | undefined,
): { title: string; body: string } | null {
  if (isStale(kind, data, now)) return null;
  const language = languageOf(locale);
  const zone = zoneOf(timeZone);
  const s = TABLE[language] ?? TABLE.en;
  const say = (key: string, args: Record<string, string | number> = {}) =>
    formatMessage(s[key] ?? TABLE.en[key] ?? '', args, language);

  const client = data.role !== 'therapist';
  const name = (data.counterpart ?? '').trim();
  const who = name || say(client ? 'notificationYourTherapist' : 'notificationYourClient');
  const at = data.scheduled_at ? new Date(data.scheduled_at) : null;
  const when = at ? formatDateTime(at, language, zone) : say('notificationBookedTime');
  const minutes = Number(data.duration_minutes ?? 50) || 50;
  const unpaid = data.payment_status === 'unpaid';
  const price = formatPrice(Number(data.price_cents ?? 0) || 0, data.currency ?? 'USD');

  switch (kind) {
    case 'session_booked':
      if (client) {
        return {
          title: say('notificationMatchedTitle', { who }),
          body: unpaid
            ? say('notificationMatchedBodyUnpaid', { when, minutes, price })
            : say('notificationMatchedBodyPaid', { when, minutes }),
        };
      }
      return {
        title: say('notificationNewSessionTitle', { who }),
        body: unpaid
          ? say('notificationNewSessionBodyUnpaid', { when, minutes })
          : say('notificationNewSessionBody', { when, minutes }),
      };
    case 'session_changed':
      return client
        ? {
          title: say('notificationChangedTitle'),
          body: say('notificationChangedBody', { when, who, minutes }),
        }
        : {
          title: say('notificationUpdatedTitle'),
          body: say('notificationUpdatedBody', { who, when, minutes }),
        };
    case 'session_cancelled':
      return {
        title: say('notificationCancelledTitle'),
        body: say('notificationCancelledBody', { who, when }),
      };
    case 'session_missed':
      return {
        title: say('notificationMissedTitle'),
        body: say('notificationMissedBody', { who, when }),
      };
    case 'session_reminder': {
      // Dart: (at.difference(now).inSeconds / 60).ceil(), never below 0.
      const left = at === null
        ? 10
        : Math.max(0, Math.ceil(Math.trunc((at.getTime() - now.getTime()) / 1000) / 60));
      const hasTime = at === null ? 'no' : 'yes';
      const time = at === null ? '' : formatTime(at, language, zone);
      return client
        ? {
          title: say('notificationReminderClientTitle', { minutes: left }),
          body: unpaid
            ? say('notificationReminderClientBodyUnpaid', { hasTime, who, time })
            : say('notificationReminderClientBody', { hasTime, who, time }),
        }
        : {
          title: say('notificationReminderTherapistTitle', { minutes: left, who }),
          body: unpaid
            ? say('notificationReminderTherapistBodyUnpaid', { hasTime, time })
            : say('notificationReminderTherapistBody', { hasTime, time }),
        };
    }
  }
  return { title: say('notificationGenericTitle'), body: say('notificationGenericBody') };
}

// The APNs body. The top-level keys besides `aps` are what
// flutter_local_notifications (22.x, isAFlutterLocalNotification) looks
// for, so the app treats the push as one of its own: shown while the app
// is open, and a tap hands `payload` (the role) to the same handler a
// local notification's tap does, opening the client's therapy screen or
// the therapist's sessions.
export function apnsPayload(
  notificationId: number,
  role: string | undefined,
  text: { title: string; body: string },
): Record<string, unknown> {
  return {
    aps: {
      alert: { title: text.title, body: text.body },
      sound: 'default',
      'thread-id': 'therapy-sessions',
    },
    NotificationId: notificationId,
    presentAlert: true,
    presentSound: true,
    presentBadge: false,
    presentBanner: true,
    presentList: true,
    payload: role === 'therapist' ? 'therapist' : 'client',
  };
}

// One push per session on screen: a later one about the same session
// replaces it, and reminders replace reminders.
export function collapseIdFor(kind: string, data: SessionData): string | undefined {
  if (!data.request_id) return undefined;
  return `${kind === 'session_reminder' ? 'r' : 's'}-${data.request_id}`;
}
