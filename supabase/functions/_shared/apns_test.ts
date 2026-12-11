// deno test --allow-env supabase/functions/_shared/apns_test.ts
import { assertEquals } from 'jsr:@std/assert@1';
import { classify } from './apns.ts';

Deno.test('APNs answers: sent, dead token, wrong environment, other failures', () => {
  assertEquals(classify({ status: 200, reason: '' }), 'sent');
  assertEquals(classify({ status: 410, reason: 'Unregistered' }), 'dead');
  assertEquals(classify({ status: 400, reason: 'Unregistered' }), 'dead');
  assertEquals(classify({ status: 400, reason: 'BadDeviceToken' }), 'wrong_env');
  assertEquals(classify({ status: 400, reason: 'DeviceTokenNotForTopic' }), 'failed');
  assertEquals(classify({ status: 429, reason: 'TooManyRequests' }), 'failed');
  assertEquals(classify({ status: 0, reason: 'network: reset' }), 'failed');
});
