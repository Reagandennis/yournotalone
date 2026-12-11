# iPhone session notifications (APNs)

Therapy-session news — booked, changed, cancelled, missed, the 10-minute
reminder — waits in `app_notifications` until a phone collects it
(migration 0010). Android collects it about every 15 minutes in the
background. iOS only lets an app run in the background when iOS decides to,
which can be hours, so iPhones are **pushed** the news the moment it
happens, through Apple's push service (APNs) directly. There is no Firebase
and no push SDK: the app hands its APNs device token to Supabase, and an Edge
Function talks to Apple.

## How it fits together

1. The app registers its install key as before, then calls
   `set_notification_device_push(key, token, env, locale, time_zone)`
   (migration 0041) with its APNs token, the language it shows and the
   phone's time zone.
2. A trigger on `app_notifications` posts `{notification_id}` to the
   `session-push` Edge Function (pg_net, with the shared secret), if the
   person has an iPhone with a token.
3. `session-push` asks `session_push_targets()` which iPhones still need it
   (not one that already collected it; for a reminder, not one that synced
   after the session was set, because it scheduled its own), writes the
   words each would have written itself — the app's own strings, in its
   language and time zone (`_shared/session_push_text.ts`) — and sends them.
4. `session_push_done()` records what was pushed. `device_session_sync()`
   then marks that news `"pushed": true`, so the app doesn't show it a
   second time. A push that failed isn't recorded, so the app still shows
   the news at its next sync, exactly as before.

Lock screen: like the app's own notifications, the counterpart's name and
the time, never what the session is about.

The push text comes from `supabase/functions/_shared/session_push_strings.json`,
a copy of the notification strings in `lib/l10n/app_*.arb`. After changing
any of them, run:

```sh
python3 tools/push_strings.py
```

`test/push_strings_test.dart` fails until you do.

## One-time setup

1. **APNs key.** [developer.apple.com](https://developer.apple.com/account/resources/authkeys/list)
   → Certificates, IDs & Profiles → Keys → **+**. Name it e.g.
   "yournotalone push", tick **Apple Push Notifications service (APNs)**,
   choose *Sandbox & Production*, Continue → Register → **Download** the
   `.p8` (only once; keep it in the password manager). Note the 10-character
   **Key ID**. Team ID is `J564F672ZL`.
2. **App ID.** Identifiers → `com.techgetafrica.yournotalone` → tick
   **Push Notifications** → Save. (Automatic signing also does this on the
   next archive, because the app's entitlements ask for it.)
3. **A shared secret** for the database to call the function with:

   ```sh
   openssl rand -hex 32
   ```

4. **Edge Function secrets:**

   ```sh
   supabase secrets set \
     APNS_KEY_ID=<key id> \
     APNS_PRIVATE_KEY="$(cat AuthKey_<key id>.p8)" \
     SESSION_PUSH_SECRET=<the secret from step 3>
   # APPLE_TEAM_ID is already set (Sign in with Apple).
   # APNS_TOPIC defaults to com.techgetafrica.yournotalone.
   ```

5. **Apply migration 0041** in the SQL Editor (or
   `supabase db query --linked -f supabase/migrations/0041_ios_push.sql`).
6. **Vault secret** (SQL Editor), the same value as step 3:

   ```sql
   select vault.create_secret('<the secret from step 3>', 'session_push_secret');
   -- Only if the function isn't at the default address:
   -- select vault.create_secret('https://<ref>.supabase.co/functions/v1/session-push', 'session_push_url');
   ```

   Until this secret exists nothing is pushed and everything works as
   before.
7. **Deploy:**

   ```sh
   supabase functions deploy session-push --no-verify-jwt
   ```

   `--no-verify-jwt` because the caller is the database, which proves itself
   with the shared secret instead.

## Checking it

- On an iPhone running a build with push (a development build uses Apple's
  sandbox, TestFlight and the App Store use production; the function tries
  the other one if Apple says the token is for it), sign in, then in the SQL
  Editor:

  ```sql
  select platform, apns_env, locale, time_zone, apns_token is not null as has_token
  from public.notification_devices order by last_seen_at desc limit 5;
  ```

- Book, move or cancel a session for that account. The push should arrive
  within seconds. Edge Functions → session-push → Logs shows
  `{sent, dead, skipped}` for each call; `net._http_response` shows the
  database's calls to it.
- Tests: `supabase/tests/run_remote.sh 0041_ios_push` (database),
  `deno test supabase/functions/_shared/session_push_text_test.ts` and
  `deno test --allow-env supabase/functions/_shared/apns_test.ts` (function).

## If something's off

| What you see | Why |
|---|---|
| `401 unauthorized` in the function logs | `SESSION_PUSH_SECRET` and the Vault secret differ |
| `503 apns_not_configured` | `APNS_KEY_ID` / `APNS_PRIVATE_KEY` / `APPLE_TEAM_ID` missing |
| `403 InvalidProviderToken` | wrong key ID or team, or the key doesn't have APNs ticked |
| `400 DeviceTokenNotForTopic` | `APNS_TOPIC` isn't the app's bundle ID |
| A token keeps being dropped | the build's push environment doesn't match the token; check `apns_env` |
| News shows twice | the phone synced before `session_push_done` landed (a second or two); harmless and rare |
