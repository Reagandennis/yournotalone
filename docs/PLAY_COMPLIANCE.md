# Play Console compliance

Everything the Play Console asks for that isn't code. Keep this current — the
Data safety form and the Health apps declaration are both re-reviewed on
every update that changes what the app collects.

## URLs

Published by `.github/workflows/pages.yml` from `docs/legal/`. One-time setup:
repository **Settings → Pages → Source = GitHub Actions**.

| Console field | URL |
|---|---|
| Privacy policy (App content → Privacy policy) | `https://reagandennis.github.io/yournotalone/privacy-policy.html` |
| Terms (store listing, optional) | `https://reagandennis.github.io/yournotalone/terms-of-service.html` |
| **Account deletion** (Data safety → account deletion) | `https://reagandennis.github.io/yournotalone/delete-account.html` |
| Support email | `reaganprezzo@gmail.com` |

## App access — reviewer credentials

The whole app is behind a Supabase login (`lib/auth/auth_gate.dart`), so a
reviewer cannot see anything without an account. Under **App content → App
access**, choose "All or some functionality is restricted" and provide:

```
Username: play-review@<your domain>
Password: <set one, store it in the password manager, not here>
Notes:    Sign in with the credentials above. Onboarding runs once; tap
          through Welcome → Features → Check-in, then "Continue with Free"
          on the paywall to reach the main app. Premium features are marked
          with a "Premium" badge and open an upgrade sheet.
```

Create that account against production Supabase. To let reviewers see the paid
surfaces without buying, set `premium_comp` on it — see section 4 of
`supabase/account_ops.sql`. (`plan_choice` no longer grants premium while
RevenueCat is live: it is written once at purchase and never cleared, so it
would keep premium alive through a cancellation.)

## Data safety form

Collected, linked to the user, **not** shared with third parties, and all of it
deletable in-app. No data is used for advertising or tracking; there is no
analytics SDK in the build (verified: no Firebase/Crashlytics/Sentry/PostHog in
`pubspec.yaml`).

| Category | Data type | Collected | Required | Purpose |
|---|---|---|---|---|
| Personal info | Name | Yes | Optional | App functionality (greeting, profile) |
| Personal info | Email address | Yes | Required | Account management, sign-in |
| Photos | Profile photo | Yes | Optional | App functionality (avatar) |
| App activity | App interactions — the days the app was opened | Yes | Required | App functionality, Analytics |
| Health & fitness | **Health info** — mood check-ins, journal entries, recovery streaks, craving logs, therapy requests, the therapist's session note, session ratings and flags | Yes | Optional | App functionality |
| Financial info | Purchase history — subscriptions and paid therapy sessions | Yes | Optional | App functionality (entitlement, session payment) — held by RevenueCat + the store |
| App activity | Other user-generated content — session rating comments, the therapist's note to the client | Yes | Optional | App functionality |
| Audio | Voice or sound recordings — therapy calls | Yes, **processed ephemerally** | Optional | App functionality |
| Photos and videos | Videos — therapy calls | Yes, **processed ephemerally** | Optional | App functionality |
| Device or other IDs | The random install key for session notifications | Yes | Required | App functionality |

Therapy calls stream live through LiveKit and are never recorded or stored.
Play still counts anything sent off the device as collected, so declare call
audio and video and answer **yes** to "processed ephemerally". LiveKit, Resend,
RevenueCat and Supabase are service providers, which the form doesn't count as
sharing.
| App activity | Practice history (meditations, breathing, sounds) | Yes | Optional | App functionality |

Security practices to declare:
- Data is encrypted in transit (TLS to Supabase).
- Users can request that data be deleted — **and can delete it in-app**
  (`lib/home/settings_tab.dart` → `AccountRepository.deleteAccount`, backed by
  `supabase/functions/delete-account`).
- Row-level security restricts every table to its owner (see
  `supabase/migrations/`).

## Permissions

| Permission | Why |
|---|---|
| `CAMERA` | Therapy video calls; taking a profile photo |
| `RECORD_AUDIO` | Therapy video calls |
| `MODIFY_AUDIO_SETTINGS`, `BLUETOOTH_CONNECT` | Routing call audio to the speaker or a headset |
| `ACCESS_NETWORK_STATE`, `CHANGE_NETWORK_STATE` | Keeping a call connected across network changes |
| `health.READ_SLEEP`, `READ_STEPS`, `READ_HEART_RATE_VARIABILITY`, `READ_RESTING_HEART_RATE`, `WRITE_MINDFULNESS` | Health Connect, once the person connects it — see "Health Connect" below |
| `USE_BIOMETRIC` | The optional journal and mood lock (Settings → Journal & mood lock): fingerprint, face or the phone's screen lock. The app only learns yes or no |

The camera is declared `required="false"`, so phones without one can still
install the app and join a call on audio.

The only foreground service type is `mediaPlayback` (sleep sounds keep playing
with the screen off); declare it under **App content → Foreground service
permissions**. WorkManager's own foreground service and its
`FOREGROUND_SERVICE_SHORT_SERVICE` permission are removed in the manifest,
because the background session check never runs in the foreground.

## Notifications and background work

There is no Firebase or other push SDK in the build. On Android, WorkManager
checks for session news about every 15 minutes — only while the person has a
pending or booked session, or is a therapist — and stops otherwise. Each check
sends a random per-install key to Supabase and shows what comes back as local
notifications. Session reminders are scheduled on the phone with
`inexactAllowWhileIdle`, so no exact-alarm permission is requested.

Data safety: the install key is an app-generated identifier used only for app
functionality, declared under Device or other IDs (see the table). It is deleted
on sign-out and with the account.

## Health apps declaration

The app is a **mental-wellness / self-care** app, not a medical device.

- It does not diagnose, treat, or make clinical claims. The in-app medical
  disclaimer is Terms §1 (`lib/legal/legal_content.dart`).
- It brokers video sessions with licensed therapists (`lib/therapy/`,
  `lib/care/`). Play expects this claim to be substantiated: keep evidence of
  each practitioner's licence on file (the therapist profile's "Licence or
  registration" field is what clients see), and be ready to supply it. Do not
  add anyone in the care team dashboard, or describe them as a therapist in the
  listing, unless that evidence exists.
- Calls are not recorded. A therapist can flag a safety concern after a
  session, which emails the care team immediately
  (`rate_therapy_session()` in migration 0009).
- Crisis resources are surfaced in-app with real, dialable numbers
  (`lib/support/crisis_resources.dart`) — required in practice for this
  category, and reachable from Settings, from a low mood check-in, and from the
  recovery and therapy screens.
- In the declaration, select the options for mental health and for remote
  consultations with licensed professionals, not only self-care.
- Target age is 16+ (Privacy Policy §"Children"). Set the content rating
  questionnaire accordingly.

## Health Connect (and Apple Health)

The app can read and write Health Connect data (`lib/health/`).
Health Connect permissions are restricted: Play reviews a declaration for
them, under **App content → Health Connect**, before a release that requests
them can go out. Declare exactly the permissions in `AndroidManifest.xml`, with
these reasons (they're also what the in-app consent screen says):

| Permission | Access | Why (for the declaration) |
|---|---|---|
| `READ_SLEEP` | Read | Suggest a wind-down or a calming exercise after a short or late night; show sleep next to the person's own mood check-ins |
| `READ_STEPS` | Read | Show how active the person's days were next to their moods |
| `READ_HEART_RATE_VARIABILITY` | Read | Notice when readings are off the person's own usual, so a calming exercise is suggested first. No diagnosis |
| `READ_RESTING_HEART_RATE` | Read | As above |
| `WRITE_MINDFULNESS` | Write | Save meditations and breathing sessions finished in the app as mindful minutes |

Not requested, on purpose: history beyond 30 days, background reads, and
`ACTIVITY_RECOGNITION` (Health Connect reads don't need it).

- **On the phone only.** Health data is read and worked on on the device and
  never sent to Supabase, Sentry or any other server, nor stored by the app
  (see the comment on `HealthService`). Under Play's definition that is not
  "collected", so the Data safety form doesn't list it; the declaration and the
  privacy policy (section "Apple Health and Health Connect", anchor `#health`)
  still describe it.
- **Rationale screen.** `HealthPermissionsRationaleActivity` answers Health
  Connect's privacy link and Android 14's permission-usage intent by opening
  the policy at `#health`. That section must be live on the website before
  the declaration is submitted.
- **Limited use.** No advertising, no data mining, no sale, no transfer. Only
  last night's sleep length can reach the home-screen widget, and only while
  the person leaves that switch on.
- **Apple.** App Store Review Guideline 5.1.3 says the same; in App Store
  Connect, App Privacy, Health & Fitness stays "not collected" for the same
  reason. The HealthKit capability is in `ios/Runner/Runner.entitlements`; the
  App ID needs HealthKit (and the App Group for the widget) in the developer
  portal, which automatic signing adds on the next archive.

## Engagement: visits, nudges and emails

- **Visits.** Each day the app is opened, one row (account, date) goes to
  `app_presence_days` (migration 0036). Data safety: App activity → App
  interactions, collected, not shared, purpose App functionality and Analytics.
- **Nudges** are local notifications on their own channel ("Suggestions and
  check-ins"), switchable in Settings → Reminders. No push service.
- **Emails** after 10 and 30 days away, through Resend, with one-click
  unsubscribe. One account in ten (the holdout group) gets no nudges or
  emails, to measure the effect: `select * from
  public.admin_engagement_retention();` in the SQL Editor.

## Journal lock, safety plan and review prompt (December 2026)

- **Journal & mood lock** (`lib/privacy/`). Optional; uses the phone's own
  biometrics or screen lock through `local_auth`. Nothing is collected: the
  phone checks the face, finger or passcode and tells the app yes or no. On
  iOS this is `NSFaceIDUsageDescription` in Info.plist.
- **Safety plan** (`lib/safety_plan/`). The person's own crisis plan, with the
  names and numbers of people they'd call. Kept only on the phone, per
  account, deleted with the account; never sent to us, so it isn't
  "collected" for the Data safety form. The app doesn't read the phone's
  contacts: numbers are typed in.
- **Review prompt** (`lib/engagement/review_prompt.dart`). The stores' own
  review sheets (Play In-App Review, StoreKit; no plugin, see
  `lib/engagement/store_review.dart`), only after good moments, never within
  days of a hard check-in or the crisis page. Counts are kept on the phone.
  Play only shows the sheet to an app installed from Play: test it with an
  internal-testing build, not a sideloaded APK.
- **iPhone session pushes** (`docs/IOS_PUSH.md`). App Store Connect → App
  Privacy: the push token is stored with the install key (Identifiers →
  Device ID, App Functionality, linked to the user, not tracking), as is the
  app language and time zone used to write the message.

## Content rating

In the questionnaire, answer that **users can interact**: clients and therapists
talk in live video calls. Calls are one-to-one, with a therapist the care team
assigned; there is no open chat and no way to find other users.

## Subscriptions

RevenueCat, entitlement `Techgetafrica Pro`. Declare the app as offering
in-app purchases / subscriptions. Note that deleting an account does **not**
cancel a subscription — this is stated on the deletion page.

Paid therapy sessions are a **one-time, consumable** in-app product, `therapy`,
priced at US$20 (`lib/billing/session_payments.dart`). It is in RevenueCat as a
consumable (`prod3c624dcc89`), and the `confirm-session-payment` Edge Function
verifies purchases with RevenueCat API v2 (`REVENUECAT_SECRET_KEY`,
`REVENUECAT_PROJECT_ID`).
Every session is paid for up front: the request is saved as a draft and only
reaches the care team once the purchase is verified (migration 0019). The
client is emailed a receipt with the cancellation policy (full refund up to
24 hours before; no refund for a late cancellation or a no-show).

To let a reviewer see a session without paying: have the review account start
a request (it stays a draft), then open it from Settings → Care team and use
**Waive fee** — that sends it on as if paid — and match it.

## Before each release

- [ ] `flutter analyze` + `flutter test` green (CI enforces this)
- [ ] Screenshots regenerated if any UI in them changed —
      `android/fastlane/metadata/android/en-US/images/` must match `docs/store/`
- [ ] A real changelog written for the build (not the
      "Bug fixes and performance improvements" placeholder)
- [ ] `version:` bumped in `pubspec.yaml`
- [ ] App content forms match the build: Data safety, Health apps, Health
      Connect, Foreground service permissions, Content rating
- [ ] Hosted legal pages published (push `docs/`) — Play links to them
- [ ] In-app product `therapy` active and priced
- [ ] Play App Signing SHA-1 registered for Google sign-in
      ([GOOGLE_SIGN_IN.md](GOOGLE_SIGN_IN.md))
- [ ] `build/symbols/` kept for this release (readable crash stack traces)
