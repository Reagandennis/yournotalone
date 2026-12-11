// Sending to iPhones through Apple's push service (APNs), straight over
// its HTTP/2 API: no Firebase, no push SDK. Used by session-push.
//
// Every request carries a provider token: an ES256 JWT signed with an APNs
// key (.p8) from Certificates, IDs & Profiles → Keys, with "Apple Push
// Notifications service (APNs)" ticked. Apple wants it reused for at least
// 20 minutes and refused after 60, so it's kept for 50.
//
// Secrets: APPLE_TEAM_ID      J564F672ZL (shared with ./apple.ts)
//          APNS_KEY_ID        the 10-character ID of the APNs key
//          APNS_PRIVATE_KEY   the .p8 file's contents, BEGIN/END lines included
//          APNS_TOPIC         the app's bundle ID (optional; the default below)

export type ApnsEnv = 'sandbox' | 'production';

const TEAM_ID = Deno.env.get('APPLE_TEAM_ID');
const KEY_ID = Deno.env.get('APNS_KEY_ID');
const PRIVATE_KEY = Deno.env.get('APNS_PRIVATE_KEY');
export const APNS_TOPIC =
  Deno.env.get('APNS_TOPIC') ?? 'com.techgetafrica.yournotalone';

const HOSTS: Record<ApnsEnv, string> = {
  production: 'https://api.push.apple.com',
  sandbox: 'https://api.sandbox.push.apple.com',
};

export function apnsConfigured(): boolean {
  return Boolean(TEAM_ID && KEY_ID && PRIVATE_KEY);
}

function base64url(bytes: Uint8Array): string {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function base64urlJson(value: unknown): string {
  return base64url(new TextEncoder().encode(JSON.stringify(value)));
}

let cached: { token: string; madeAt: number } | null = null;
const TOKEN_LIFETIME_MS = 50 * 60 * 1000;

async function providerToken(): Promise<string> {
  if (cached && Date.now() - cached.madeAt < TOKEN_LIFETIME_MS) return cached.token;
  if (!apnsConfigured()) throw new Error('apns_not_configured');

  // Secrets pasted through the dashboard sometimes arrive with literal "\n".
  const pem = PRIVATE_KEY!.replace(/\\n/g, '\n');
  const der = Uint8Array.from(
    atob(pem.replace(/-----[^-]+-----/g, '').replace(/\s+/g, '')),
    (c) => c.charCodeAt(0),
  );
  const key = await crypto.subtle.importKey(
    'pkcs8',
    der,
    { name: 'ECDSA', namedCurve: 'P-256' },
    false,
    ['sign'],
  );
  const signingInput = [
    base64urlJson({ alg: 'ES256', kid: KEY_ID }),
    base64urlJson({ iss: TEAM_ID, iat: Math.floor(Date.now() / 1000) }),
  ].join('.');
  // WebCrypto's ECDSA signature is already r‖s, which is what JWS expects.
  const signature = await crypto.subtle.sign(
    { name: 'ECDSA', hash: 'SHA-256' },
    key,
    new TextEncoder().encode(signingInput),
  );
  const token = `${signingInput}.${base64url(new Uint8Array(signature))}`;
  cached = { token, madeAt: Date.now() };
  return token;
}

export interface ApnsMessage {
  token: string;
  payload: Record<string, unknown>;
  // Seconds since the epoch after which Apple stops trying; 0 = only now.
  expiration?: number;
  collapseId?: string;
}

interface Attempt {
  status: number;
  reason: string;
}

async function post(env: ApnsEnv, message: ApnsMessage, retried = false): Promise<Attempt> {
  const headers: Record<string, string> = {
    authorization: `bearer ${await providerToken()}`,
    'apns-push-type': 'alert',
    'apns-priority': '10',
    'apns-topic': APNS_TOPIC,
    'content-type': 'application/json',
  };
  if (message.expiration !== undefined) {
    headers['apns-expiration'] = String(Math.max(0, Math.floor(message.expiration)));
  }
  if (message.collapseId) headers['apns-collapse-id'] = message.collapseId;

  let response: Response;
  try {
    response = await fetch(`${HOSTS[env]}/3/device/${message.token}`, {
      method: 'POST',
      headers,
      body: JSON.stringify(message.payload),
    });
  } catch (e) {
    return { status: 0, reason: `network: ${e instanceof Error ? e.message : e}` };
  }
  if (response.ok) {
    await response.body?.cancel();
    return { status: response.status, reason: '' };
  }
  const body = await response.json().catch(() => ({}));
  const reason = typeof body.reason === 'string' ? body.reason : '';
  // A token Apple says is stale or wrong: make a new one and try once more.
  if (
    !retried && response.status === 403 &&
    (reason === 'ExpiredProviderToken' || reason === 'InvalidProviderToken')
  ) {
    cached = null;
    return post(env, message, true);
  }
  return { status: response.status, reason };
}

export type SendResult =
  | { outcome: 'sent'; env: ApnsEnv }
  | { outcome: 'dead'; reason: string }
  | { outcome: 'failed'; reason: string };

// What one answer from Apple means for the device token.
export function classify(attempt: Attempt): 'sent' | 'dead' | 'wrong_env' | 'failed' {
  if (attempt.status >= 200 && attempt.status < 300) return 'sent';
  if (attempt.status === 410 || attempt.reason === 'Unregistered') return 'dead';
  // A development build's token sent to production, or the other way round.
  if (attempt.status === 400 && attempt.reason === 'BadDeviceToken') return 'wrong_env';
  return 'failed';
}

// Sends to the environment the phone registered, and on BadDeviceToken
// once to the other one (a development build's token is only good on the
// sandbox, a TestFlight or App Store build's only on production). A token
// neither accepts is dead.
export async function sendPush(env: ApnsEnv, message: ApnsMessage): Promise<SendResult> {
  const first = await post(env, message);
  const verdict = classify(first);
  if (verdict === 'sent') return { outcome: 'sent', env };
  if (verdict === 'dead') return { outcome: 'dead', reason: first.reason || String(first.status) };
  if (verdict === 'failed') return { outcome: 'failed', reason: `${first.status} ${first.reason}` };

  const other: ApnsEnv = env === 'production' ? 'sandbox' : 'production';
  const second = await post(other, message);
  switch (classify(second)) {
    case 'sent':
      return { outcome: 'sent', env: other };
    case 'dead':
    case 'wrong_env':
      return { outcome: 'dead', reason: second.reason || 'BadDeviceToken' };
    default:
      return { outcome: 'failed', reason: `${second.status} ${second.reason}` };
  }
}
