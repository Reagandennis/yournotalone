// Sends therapy-session news to iPhones the moment it happens, through
// Apple's push service (APNs) directly: no Firebase, no push SDK.
//
// Android collects the same news itself about every 15 minutes
// (lib/notifications/session_notifications.dart). iOS lets an app check in
// the background only when it chooses to, which can be hours, so an iPhone
// is told by push instead (docs/IOS_PUSH.md).
//
//   1. A row lands in app_notifications (booked, changed, cancelled,
//      missed, reminder — migration 0010 and later).
//   2. Its trigger (0041) posts {notification_id} here with the shared
//      secret, if the person has an iPhone that gave the app a push token.
//   3. session_push_targets() says which of their iPhones still need it:
//      not those that already collected it, and for a reminder not those
//      that synced after the session was set (they scheduled their own).
//   4. Each gets the words the app would have written, in its language and
//      time zone (../_shared/session_push_text.ts). News already stale is
//      not sent.
//   5. session_push_done() records what was pushed, so the app's next sync
//      doesn't show it a second time, and drops tokens Apple says are dead.
//      A push that failed for any other reason isn't recorded: the app shows
//      it at its next sync, as before.
//
// Deploy:  supabase functions deploy session-push --no-verify-jwt
// Secrets: SESSION_PUSH_SECRET (the same value as the Vault secret
//          session_push_secret), APPLE_TEAM_ID, APNS_KEY_ID,
//          APNS_PRIVATE_KEY, APNS_TOPIC (optional) — see ../_shared/apns.ts.

import { createClient } from 'jsr:@supabase/supabase-js@2';
import { type ApnsEnv, apnsConfigured, sendPush } from '../_shared/apns.ts';
import {
  apnsPayload,
  collapseIdFor,
  describeSessionPush,
  type SessionData,
  staleAt,
} from '../_shared/session_push_text.ts';

const SUPABASE_URL = Deno.env.get('SUPABASE_URL')!;
const SERVICE_ROLE_KEY = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;
const SECRET = Deno.env.get('SESSION_PUSH_SECRET') ?? '';

interface Target {
  id: number;
  kind: string;
  data: SessionData;
  devices: {
    key_hash: string;
    token: string;
    env: ApnsEnv | null;
    locale: string | null;
    time_zone: string | null;
  }[];
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { 'Content-Type': 'application/json' },
  });
}

// Compares hashes, so how long it takes says nothing about the secret.
async function authorized(header: string | null): Promise<boolean> {
  if (!SECRET || !header?.startsWith('Bearer ')) return false;
  const digest = async (value: string) =>
    new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(value)));
  const [given, expected] = await Promise.all([
    digest(header.slice('Bearer '.length).trim()),
    digest(SECRET),
  ]);
  let difference = 0;
  for (let i = 0; i < expected.length; i++) difference |= given[i] ^ expected[i];
  return difference === 0;
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);
  if (!(await authorized(req.headers.get('Authorization')))) {
    return json({ error: 'unauthorized' }, 401);
  }
  if (!apnsConfigured()) return json({ error: 'apns_not_configured' }, 503);

  const body = await req.json().catch(() => null);
  const id = Number(body?.notification_id);
  if (!Number.isSafeInteger(id) || id <= 0) return json({ error: 'bad_request' }, 400);

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: target, error } = await admin.rpc('session_push_targets', {
    p_notification_id: id,
  });
  if (error) {
    console.error('session_push_targets failed', error.message);
    return json({ error: 'targets_failed' }, 500);
  }
  const news = target as Target | null;
  if (!news || news.devices.length === 0) return json({ sent: 0, dead: 0, skipped: 0 });

  const now = new Date();
  const stale = staleAt(news.kind, news.data);
  // Apple keeps trying an offline phone until the news would be stale;
  // news with no time, for a day.
  const expiration = Math.floor(
    (stale ? stale.getTime() : now.getTime() + 24 * 3600 * 1000) / 1000,
  );

  const sent: string[] = [];
  const dead: string[] = [];
  const envFixes: Record<string, ApnsEnv> = {};
  let skipped = 0;

  await Promise.all(news.devices.map(async (device) => {
    const text = describeSessionPush(
      news.kind,
      news.data,
      now,
      device.locale,
      device.time_zone,
    );
    if (!text) {
      skipped++;
      return;
    }
    const env: ApnsEnv = device.env === 'sandbox' ? 'sandbox' : 'production';
    const result = await sendPush(env, {
      token: device.token,
      payload: apnsPayload(news.id, news.data.role, text),
      expiration,
      collapseId: collapseIdFor(news.kind, news.data),
    });
    switch (result.outcome) {
      case 'sent':
        sent.push(device.key_hash);
        if (result.env !== env) envFixes[device.key_hash] = result.env;
        break;
      case 'dead':
        dead.push(device.key_hash);
        console.warn(`push ${news.id}: token dropped (${result.reason})`);
        break;
      default:
        skipped++;
        console.error(`push ${news.id}: not sent (${result.reason})`);
    }
  }));

  if (sent.length || dead.length) {
    const { error: doneError } = await admin.rpc('session_push_done', {
      p_notification_id: news.id,
      p_sent: sent,
      p_dead: dead,
      p_env: envFixes,
    });
    if (doneError) console.error('session_push_done failed', doneError.message);
  }
  return json({ sent: sent.length, dead: dead.length, skipped });
});
