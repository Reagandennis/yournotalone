# Store listing for MindPillars (draft)

Written 26 December 2026 with phase 5 of the redesign. Nothing here has been sent to App Store Connect or the Play Console: the live listings still say yournotalone (`docs/store/app_store_listing.md`) and Δεν είσαι μόνος (`docs/store/play_listing.md`). This is the copy to paste when the redesign ships. Character counts are in brackets after each heading.

## Before it is pasted

- **The web addresses** below are the ones in the live listing. If the legal pages move to mindpillars.app, change them here and in the app together.
- **The therapy line** no longer names a price, because the app now shows the price for the member's country. If one price is wanted in the listing, it has to be true everywhere the listing is shown.
- **Free and Premium** is word for word from the live listing; it was not re-checked against the entitlements.
- **Renaming a live app** on the App Store needs a new version in review; on Play the name changes with the next listing update.

## App Store

### Name (11 of 30)

MindPillars

### Subtitle (28 of 30)

Daily calm & real therapists

### Promotional Text (164 of 170)

One check-in and one short practice a day, chosen for how you feel. Meditations, sounds, journaling and recovery tools, with a licensed therapist when you want one.

### Keywords (96 of 100)

mental health,anxiety,mood tracker,therapy,meditation,sleep,stress,CBT,breathing,self care,diary

### What's New in This Version (609 of 4000)

MindPillars has a new name, a new look and a simpler shape.

• A new name and icon: yournotalone is now MindPillars. Your account, journal and subscription are exactly where you left them.
• Today: check in, then one practice chosen for how you feel.
• Explore: four doors (Journal & mood, Meditate, Recovery, Wellbeing), so everything has one place.
• Therapy has its own tab, and shows where your request stands.
• You: your progress, your plan and Settings together.
• A shorter start for new members: six screens from opening the app to your first practice.
• Calmer screens throughout, in light and dark.

### Description (2895 of 4000)

MindPillars is a gentle mental-wellness companion built on one idea: you're not alone. Each day it asks how you are, then offers one short practice that fits, with a real, licensed therapist behind it when you want more than an app.

ONE SMALL THING A DAY
Open Today, tap how you feel, and get one practice picked for that answer: a breathing exercise, a meditation, a page to write, a sound to fall asleep to. A few minutes is enough.

A PLAN THAT STARTS WITH YOU
Tell MindPillars how you have been, what would help and how much time you have, and it builds your first week around that. Change your answers whenever life changes.

FOUR PILLARS, EVERYTHING IN ITS PLACE
Journal & mood: a private place to write it out, with gratitude, guided prompts and free writing, and mood check-ins that build into a picture of your weeks.
Meditate: guided sessions like Morning Grounding, Anxiety Relief, Body Scan and Sleep Wind-down, plus breathing exercises (box breathing, 4-7-8, slow exhale) with a calm visual to breathe along with.
Recovery: taking things one day at a time? The urge-surfing guide is there for the hardest minutes, free for everyone, always, alongside a daily pledge and trigger log.
Wellbeing: rainfall, ocean waves, a distant storm, fireside, white and brown noise, deep focus and crickets at night, and practical toolkits for anxiety, low mood, stress and sleep drawn from cognitive behavioural therapy (CBT).

TALK TO A REAL THERAPIST
Private one-to-one video sessions with licensed therapists, right in the app. Tell us what you'd like to focus on and when you could meet, and our care team matches you personally. The price for your country is shown before you ask, and there is no subscription for therapy.

GENTLE REMINDERS
One optional nudge a day, at the time you choose, so caring for yourself becomes a habit, not an afterthought.

FREE & PREMIUM
The essentials are free, including unlimited journaling, mood check-ins with your last 30 days of history, urge surfing and a taste of everything. Premium unlocks the full meditation and sound library, every toolkit exercise, your whole mood history and your progress insights.

Premium is an auto-renewing subscription, monthly or yearly, each starting with a free trial. Payment is charged to your Apple Account when you confirm the purchase, and the subscription renews automatically unless you cancel at least 24 hours before the end of the current period. Manage or cancel any time in your App Store account settings.

A NOTE THAT MATTERS
MindPillars supports your wellbeing, but it is not a medical device and does not provide diagnosis or emergency care. If you are in crisis or immediate danger, call your local emergency number right away.

Terms of Use: https://yournotalone.techgetafrica.com/terms-of-service
Privacy Policy: https://yournotalone.techgetafrica.com/privacy-policy

You don't have to do this alone.

## Google Play

### App name (29 of 30)

MindPillars: You're not alone

### Short description (80 of 80)

A daily check-in, one short practice, and a licensed therapist when you want one

### Full description

The App Store description above, with the Premium paragraph's second half replaced by:

> Premium is an auto-renewing subscription, monthly or yearly, each starting with a free trial. Payment is charged to your Google Play account, and the subscription renews automatically unless you cancel before the end of the current period. Manage or cancel any time in Google Play, under Payments & subscriptions.

## The icon

| Where | File | Size |
| --- | --- | --- |
| App Store | `docs/design/store/icon_1024.png` | 1024 × 1024, no transparency |
| Google Play | `docs/design/store/icon_512.png` | 512 × 512 |

Both are the four glass columns from phase 0, with no wordmark. The icons inside the app builds (`ios/Runner/Assets.xcassets`, `android/app/src/main/res/mipmap-*`) were made from the same master, `assets/icon/app_icon.png`.

## The screenshots

`flutter test test/preview_store_listing.dart` draws all eight from the real screens, so they already show the redesign. They land in `build/store_listing/app_store/` (1290 × 2796, the 6.9-inch iPhone) and `build/store_listing/play/` (1080 × 1920). Small copies for looking at are in `docs/design/phase5/store/`.

| # | File | Headline | Screen |
| --- | --- | --- | --- |
| 1 | 01_brand | You're not alone. | The mark, the name and the five mood faces |
| 2 | 02_toolkit | Small steps to a calmer mind | Six tiles: Meditate, Sleep, Thoughts, Stress, Journal, Therapy |
| 3 | 03_check_in | Check in with how you feel | Today: the check-in and the day's one practice |
| 4 | 04_meditate | Breathe easier in a few minutes | A guided meditation |
| 5 | 05_sleep | Wind down and drift off | The sound player, at night |
| 6 | 06_therapy | Talk to a licensed therapist | Therapy, first visit |
| 7 | 07_thoughts | Untangle anxious thoughts | The CBT toolkit |
| 8 | 08_journal | Put the day into words | Journal & mood |

Still to make by hand: the iPad set (13-inch, 2064 × 2752), which the tool does not draw, and Play's feature graphic (1024 × 500), where `docs/store/feature_graphic.png` still carries the old name.
