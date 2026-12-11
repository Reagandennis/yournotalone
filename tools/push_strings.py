#!/usr/bin/env python3
"""Copies the session-notification strings from the app's ARB files into
supabase/functions/_shared/session_push_strings.json, for the session-push
Edge Function (docs/IOS_PUSH.md).

An iPhone push is written on the server, but in the words the app would
use itself: the same ARB strings, in the language the phone registered.
Run this after changing any of KEYS below in lib/l10n/app_*.arb:

    python3 tools/push_strings.py

test/push_strings_test.dart fails while the JSON is out of date.
"""

import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
ARB_DIR = ROOT / "lib" / "l10n"
OUT = ROOT / "supabase" / "functions" / "_shared" / "session_push_strings.json"

# The languages the app ships (lib/l10n/README.md); `zh` is Simplified.
LANGUAGES = ["en", "fr", "de", "es", "zh"]

# Every string describeSessionNotification() in
# lib/notifications/session_notifications.dart uses.
KEYS = [
    "notificationYourTherapist",
    "notificationYourClient",
    "notificationBookedTime",
    "notificationMatchedTitle",
    "notificationMatchedBodyUnpaid",
    "notificationMatchedBodyPaid",
    "notificationNewSessionTitle",
    "notificationNewSessionBody",
    "notificationNewSessionBodyUnpaid",
    "notificationChangedTitle",
    "notificationChangedBody",
    "notificationUpdatedTitle",
    "notificationUpdatedBody",
    "notificationCancelledTitle",
    "notificationCancelledBody",
    "notificationMissedTitle",
    "notificationMissedBody",
    "notificationReminderClientTitle",
    "notificationReminderClientBodyUnpaid",
    "notificationReminderClientBody",
    "notificationReminderTherapistTitle",
    "notificationReminderTherapistBodyUnpaid",
    "notificationReminderTherapistBody",
    "notificationGenericTitle",
    "notificationGenericBody",
]


def main() -> None:
    english = json.loads((ARB_DIR / "app_en.arb").read_text(encoding="utf-8"))
    out = {
        "_generated": "by tools/push_strings.py from lib/l10n/app_*.arb; don't edit",
    }
    for language in LANGUAGES:
        arb = json.loads(
            (ARB_DIR / f"app_{language}.arb").read_text(encoding="utf-8")
        )
        # A string not translated yet reads in English, as in the app.
        out[language] = {key: arb.get(key, english[key]) for key in KEYS}
    OUT.write_text(
        json.dumps(out, ensure_ascii=False, indent=2) + "\n", encoding="utf-8"
    )
    print(f"Wrote {OUT.relative_to(ROOT)} ({len(KEYS)} strings x {len(LANGUAGES)})")


if __name__ == "__main__":
    main()
