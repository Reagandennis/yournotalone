# MindPillars redesign plan

Branch: `design-new`. Written 2026-12-25 from a review of the live app and the owner's answers.
Nothing here removes a feature; it regroups what exists and gives it one look.

## Decisions

| Question | Decision |
| --- | --- |
| What feels wrong | Home, Explore, the overall look, and the app in general |
| The one daily action | Check in, then one practice |
| Navigation | Today · Explore · Therapy · You |
| Feel | Headspace: warm, bold colour, rounded, illustrated |
| App name | MindPillars (tagline: "You're not alone") |
| Icon | Four glass columns, no text. Light by default, navy in dark mode |
| Glass inside the app | Bars and sheets only; cards stay solid |
| The four pillars | Journal & mood (red), Meditate (blue), Recovery (ink), Wellbeing (yellow) |
| Illustration | Drawn in code, grown from the blob mood faces and the two-figure therapy art |
| First run | Account first, cut from about ten screens to six |
| Main audience | Adults in the UK and US |
| Rollout | Phase by phase, each approved in the simulator before the next |

## What is wrong today

1. Three names for one product: yournotalone, Δεν είσαι μόνος, MindPillars.
2. Three tabs (Home, Explore, Settings). Settings holds a third of the bar; therapy, journal and progress have no place of their own; "Your plan" sits inside Settings.
3. Home stacks up to 14 cards of equal weight, so there is no single next step.
4. Explore sorts the same content five ways (need chips, four tiles, 7-day courses, featured programs, collections) under a floating "Book a session" card. "Well being" opens Sounds.
5. No visual system: the four-colour stripe under every title, colours without meaning, about five card styles, four header styles, lists that read as a wall of Premium locks.
6. About ten screens between install and the first useful moment.
7. The icon carries a name and tagline nobody can read at icon size, on a drawing that fills half the tile.

## Structure

### Today
Top to bottom, and nothing else:
1. Greeting and date, with the crisis shield always in the top right.
2. Check-in: the five faces. Once answered it folds to one line ("Feeling low · change").
3. Your practice for today: one large illustrated card in its pillar colour with a Start button, chosen by mood, then plan step, then time of day (the existing recommendation logic). Two small "or try" alternatives under it.
4. Keep going: course progress and the weekly rhythm as one compact strip.
5. A session card, only when a therapy session is coming up (and the therapist banner under the check-in for people having a hard time, as now).

The night card stays: late at night, one quiet thing replaces 3 and 4.

### Explore
1. Search.
2. "What do you need right now?" chips (the one route that cuts across everything).
3. The four pillars as four large illustrated doors, each in its colour.
4. Programmes: one shelf for the 7-day courses and the three toolkits (CBT, Sleep, Stress), each labelled as what it is.

Every pillar page uses one template: illustrated header in the pillar colour, "Start here" with a free item, then shelves by type. Free items come first. A locked item shows a small lock on its thumbnail; the word Premium appears only when it is opened.

| Pillar | Colour | Holds |
| --- | --- | --- |
| Meditate | Blue | Guided meditations, breathing exercises |
| Wellbeing | Yellow | Sounds, Sleep better, Manage stress, reads |
| Journal & mood | Red | Journal, prompts, mood history, CBT thought tools |
| Recovery | Ink | Recovery tools, pledge, milestones, insights |

### Therapy
- Before a first request: illustration, what it is, the price for their country, three steps, Request a session, common questions.
- After: a status line (Requested, Matched, Scheduled), the next session with Join, a prep note, past sessions and ratings.

### You
- Header: photo, name, Free or Premium. A gear opens Settings.
- Progress: weekly rhythm, mood week and history, insights.
- My things: Journal, Saved, Downloads.
- My plan: the six plan rows now in Settings become one screen.
- Support: crisis resources, safety plan, FAQ, contact.
- Care team tools, for admins and therapists only.
- Settings (behind the gear): account, reminders, app lock, health, appearance, language, calm visuals, restore purchases, legal, log out, delete account.

### Where each current thing goes

| Today it is | It moves to |
| --- | --- |
| Home: quick access tiles | Explore, as the four pillar doors |
| Home: health link prompt | You → Settings → Health, offered once after the first week |
| Home: today's read | One of the "or try" alternatives, and Wellbeing → reads |
| Home: saved strip | You → Saved |
| Home: insights teaser | You → Progress |
| Home: therapy banner | Therapy tab (banner stays for hard-time users) |
| Explore: collections list | Inside each pillar page |
| Explore: floating Book a session | Therapy tab |
| Settings tab | You → gear |
| Settings: Your plan rows | You → My plan |

## First run: ten screens to six

1. Welcome: three illustrated promises, Create account, Apple, Google, Log in (intro, welcome and features merged).
2. Create account (email sign-up keeps its confirm-and-resend step).
3. How are you feeling these days, and what would help.
4. How much time, and when.
5. Your plan, with the reminder time and the notification request inside it.
6. Premium offer showing the plan and "Day 1 is free", then straight into Today with Day 1 as the practice.

## Design system: warm and illustrated

- **Type.** Poppins on Android, San Francisco on iPhone (as already decided). Six sizes only: 28, 22, 17, 15, 13, 12.
- **Colour.** Paper and ink stay. Each pillar colour gets three steps (solid, soft, tint) for light and dark. A colour appears only where it names its pillar. Red also stays for crisis and errors, always with its shield or warning icon.
- **The four-colour stripe** appears on brand moments only (splash, welcome, the You header), not under every title.
- **Shape.** Radius 24 on hero cards, 16 on plain cards, fully rounded buttons.
- **Cards.** Two kinds: Hero (solid pillar colour with an illustration) and Plain (the card colour). The tinted and grey variants retire.
- **Headers.** One pattern: large left-aligned title, a round back button, no stripe.
- **Buttons.** Primary is an ink pill, secondary a soft pill, then plain text.
- **Illustration.** One code-drawn family of blob characters and simple shapes (sun, moon, waves, columns), used for hero cards, pillar doors, empty states, first run and therapy.
- **Glass.** Frosted tab bar, top bar once the page scrolls, bottom sheets and player controls. Solid fallback where blur is costly or Reduce Transparency is on.
- **Motion.** Short and soft (200 to 300 ms); follows the existing calm-visuals setting.
- **Access.** AA contrast, 48-point touch targets, text up to 130% without clipping.

## Icon and name

- Four glass columns, no text, filling the tile. Concepts C (light) and D (navy) were chosen; the final art is redrawn cleanly and tested from 29 to 1024 px.
- iPhone: a layered icon so the system applies its own glass, with light, dark and tinted versions; a flat PNG set for older iOS.
- Android: adaptive icon (columns over paper) plus a single-colour layer for themed icons. Android has no dark-mode launcher icon, so it shows the light one.
- The same mark replaces the logo on the splash (columns rise, then "MindPillars"), welcome screen, privacy cover, Settings footer, web favicon, desktop icons and the 512 px store icon.
- "MindPillars" replaces "yournotalone" in the app title, the name under the icon and every screen that names the app, in all five languages.
- The bundle and package ids do not change. Renaming the store listings and replacing store screenshots are store-console steps for the owner; assets and copy are prepared in phase 5.

## Phases

Each phase ends with: analyzer clean, test suite green, the app in the iOS simulator and an Android emulator, and the owner's approval.

0. **Foundations, icon and name.** Colour steps, type scale, the two cards, header, buttons, glass bar, illustration kit; the new icon, splash and name. Review: icon on the home screen, splash, and a debug-only gallery of the components.
1. **Navigation and Today.** Four tabs on a glass bar; the new Today; You and Therapy as shells holding today's content regrouped.
2. **Explore.** The four doors, Programmes shelf, pillar page template, quiet locks, player controls.
3. **Therapy and You.** Therapy states; You with progress, my things, my plan; Settings behind the gear.
4. **First run and Premium offer.** Six screens, new welcome, restyled paywall.
5. **Sweep.** Inner screens (journal, tools, recovery, crisis, safety plan, care dashboards), dark mode, iPad, iPhone variants, five languages, large text, golden previews, store icon, screenshot list and listing copy.

### Phase 0: built and approved 26 December 2026

What changed for someone using the app: the icon, the name under it and on every screen that names the app (MindPillars), the splash, and the logo wherever it appears. No screen's layout has changed yet.

- **Mark.** `lib/design/pillars_mark.dart` draws the four columns. The splash, the logo on Home, sign-in, welcome and the lock cover, and every icon file come from it. The old logo pictures moved to `docs/design/old_logo/`; the splash layer pictures are gone from the bundle.
- **Icon.** iPhones on iOS 26 and later use `ios/Runner/AppIcon.icon`, a layered Icon Composer file the system lights as glass, with light, dark (navy), tinted and clear versions. Older iPhones, Android (adaptive, with a themed single-colour layer), web and desktop use flat pictures. To change the drawing: edit the painter, run `flutter test test/export_brand_icons.dart`, copy `build/brand_icons/column_*.png` into `ios/Runner/AppIcon.icon/Assets/`, then `dart run flutter_launcher_icons`.
- **Design system.** `lib/design/tokens.dart` (four pillars at two strengths each, type scale, spacing, radii), `components.dart` (pill button, hero card, plain card and tile, page header, tags, glass surface, glass tab bar, lock mark), `illustration.dart` (seven drawings in one family).
- **Gallery.** `lib/design/gallery_screen.dart`, debug builds only: Settings, bottom of the page, "Design gallery". `flutter test test/preview_design_gallery.dart` renders it to `build/design_gallery/`. Pictures from the review are in `docs/design/phase0/`.
- **Name.** One constant, `appName` in `lib/brand.dart`; strings in five languages; the Android label, the iPhone display name, the widget extension and the web manifest. Package and bundle ids, URL schemes and channel names are unchanged.

Left for the owner: the store listings still say yournotalone (phase 5 prepares the name, icon and screenshots); the Privacy Policy and Terms on the website need the same one-line name change made in the app and in `docs/legal/`.

### Phase 1: built and approved 26 December 2026

What changed for someone using the app: four tabs instead of three, on a floating glass bar; a new first screen, Today; a You tab; Therapy as a tab of its own; Settings behind the gear on You.

- **Tabs.** `lib/home/home_shell.dart`: Today · Explore · Therapy · You (`ShellTab`), on the glass bar on phones (iPhone and Android) and a rail on iPad and wide windows. Therapy and You are built the first time they are opened. A session notification opens the Therapy tab; the check-in reminder opens Today.
- **Today.** `lib/home/home_tab.dart` (the class is still `HomeTab`). Top to bottom: date and greeting with the crisis shield in the top right; the check-in, which folds to one line once answered ("Feeling good · Change"); one practice for today as a hero card in its pillar's colour, with up to two "Or try" rows (`TodayPractice`); "Keep going", the weekly rhythm and course progress in one card (`lib/home/keep_going_card.dart`); a session card only when a session is booked.
- **How the practice is chosen.** In this order: after an awful or low check-in, something gentle; else the open day of the course under way (starting it ticks the day off); else what fits the check-in; else the first suggestion for the time of day; else the day's prompt or read. A course day that opens tomorrow is not offered today, whoever suggests it. Between midnight and five the night card, restyled as the same hero card, replaces the practice and Keep going.
- **You.** `lib/home/you_tab.dart`: Progress (rhythm, the week of moods, practice, insights), My things (Journal, Saved, Downloads), My plan, Support, Care team (staff only), and the gear to Settings (`SettingsScreen`).
- **Therapy.** `TherapyScreen(embedded: true)` is the third tab, with the content it had. Explore's floating "Book a session" card is gone.
- **Off Today**, as the table above says: quick-access tiles, the health prompt, the saved strip, the week of faces, the practice summary and the insights teaser. Also gone, with nothing in their place yet: "Continue" for the last practice and the "More for …" link.
- **Colour and drawing per item.** `lib/design/content_look.dart` decides which pillar and which drawing a piece of content gets.
- **Fixed on the way.**
  - iPhone text was drawn in PingFang, the Chinese fallback font, in place of San Francisco, across the whole app (wide dots and hyphens, loose words). The named fallback is now for Android only and iOS finds its own font for Chinese (`fontFallbackFor` in `lib/brand.dart`). Seen in the simulator; `main` has the same code, so the released iPhone app is worth a look.
  - A phone set to Simplified Chinese showed dates in English, on Today and in therapy: the app runs as `zh_Hans` there, which has no date names of its own. Both now use the language's.
  - "Not for me" was drawn in the system font, not the app's.
- **For looking at it.** `flutter test test/preview_phase1.dart` renders Today in its states and You to `build/phase1/`; pictures from the review are in `docs/design/phase1/`. In debug builds only, `--dart-define=TODAY_HOUR=10` pins the hour Today goes by and `--dart-define=SHELL_TAB=3` opens the app on a given tab.

Still as before, for later phases: Settings keeps its "Your plan" and Support rows until phase 3, so a few rows are in both You and Settings; screens deeper in the app that link to therapy open it as a page; Explore and the inner screens are unchanged.

### Phase 2: built 26 December 2026

Approved in advance with phases 3 to 5 ("I approve everything"), so this was built without stopping. What changed for someone using the app: Explore is one short page instead of five sections, and everything in it is behind one of four doors.

- **Explore.** `lib/home/explore_tab.dart`: search, "What do you need right now?", the four pillars as four doors in their colours with their drawings, and one Programs shelf. The collections list, the featured-programmes panel and the separate courses block are gone; what they held is on the pillar pages. On iPhone the large title and the search field in the bar are kept.
- **Pillar pages.** `lib/explore/pillar_pages.dart` says what each pillar holds; `lib/explore/pillar_screen.dart` is the one template all four use: the drawing on the pillar's colour, "Start here" with one free thing (for what the person said they came for, when the pillar has something for it), the pillar's own screens, then a shelf per kind with three items, free ones first, and "See all".
  - Meditate: guided meditations, breathing exercises.
  - Wellbeing: sounds ("See all" opens the sounds screen with its filters), tools, short reads, and the Sleep better and Manage stress toolkits.
  - Journal & mood: My journal, Free write, Mood history; journal prompts ("See all" opens the prompts in their groups), CBT tools, short reads, and the CBT toolkit.
  - Recovery: My recovery (pledge, urges, milestones) and the recovery tools.
  - A test checks that every item in the index is on some shelf, and that every pillar has something free to start with.
- **Programs.** The three 7-day courses and the three toolkits on one shelf, each labelled "7-day course" or "Toolkit". A course shows where you are in it ("Day 2 of 7 · ready today") and a ring that fills; the course you are on comes first. "CBT for Therapy" is now "CBT thought tools".
- **Quiet locks.** A locked item shows a small lock on its thumbnail and nothing else; the yellow "Premium" chip is gone from every list (`ContentRow`, and `PremiumChip`, which the sounds, meditations, journal, recovery, course and toolkit screens use). A screen reader still hears "Premium". The word appears when a locked item is opened, on the sheet that explains it.
- **Players.** The sound player's controls (stop, play, background, volume, sleep timer) and the meditation session's (voice and sound chips, play) sit on one glass panel at the foot of the screen, over whichever background is chosen.
- **Design system.** `PillarDoor`; `PlainTile` takes an `eyebrow`; `pillarOfNeed` gives a course its pillar; `ContentRow` uses the system's card, type and icon holder.
- **For looking at it.** `flutter test test/preview_phase2.dart` renders Explore (phone, tablet, large text), the four pillar pages and the two players to `build/phase2/`; pictures are in `docs/design/phase2/`. The preview tools now share `test/preview_kit.dart`.

Left for phase 5: the screens behind the doors (sounds, meditations, journal hub, recovery, the toolkit hubs) keep their old headers and cards; the strings and pictures the old Explore used are still in the project, unused.

### Phase 3: built 26 December 2026

Approved in advance. What changed for someone using the app: the Therapy tab says where they are (nothing asked yet, requested, matched, scheduled) instead of showing one long page for everyone, and Settings is a short list because the plan, the help and the downloads have moved to You.

- **Therapy, before a first request.** `lib/therapy/therapy_screen.dart`: the drawing, one line on what it is, the price for their country with the button, "How it works" in three steps, and "Common questions" with a link to all of them. Someone who has had a session before gets the offer without the introduction, then their past sessions.
- **Therapy, after.** A status line of three steps (Requested, Matched, Scheduled) above the session card; the card keeps the therapist, the time, the payment and Join. Once a session is confirmed, a "Before your session" row opens a journal entry to note what to talk about. Past sessions and their ratings follow.
- **Paying, said honestly.** Sessions are charged through Paystack in Kenyan shillings, by M-Pesa or Airtel Money only. Where those are not used (the UK and US among them), the price card now says "Card payment is coming", and offers "Tell me when I can pay by card" in place of a request that would end at a payment they cannot make. Someone abroad who does have M-Pesa or Airtel Money can still go on ("I can pay with M-Pesa or Airtel Money"). Kenya and the other mobile-money countries see what they saw before.
  - The countries are one list, `mobileMoneyCountries` in `lib/therapy/therapy_repository.dart`: nineteen where M-Pesa or Airtel Money operate. It is deliberately generous; if Paystack only takes Kenyan wallets on this account, trim it to Kenya.
  - "Tell me when" writes `therapy_card_notify` (the country) and `therapy_card_notify_at` to the person's own account. Section 6 of `supabase/account_ops.sql` lists who asked, counts them by country, and clears the note once they have been written to. Nothing was changed in the database.
- **You.** Progress now ends with health: sleep and steps once Apple Health or Health Connect is linked, and before that one offer to link it, made after the first week and never again once turned down (`lib/health/health_card.dart`). "My plan" opens its own screen. Support gained Contact us and Rate MindPillars, next to crisis resources, the safety plan and the FAQ.
- **My plan.** `lib/home/my_plan_screen.dart`: "See my plan", then the six answers it is built from (how you're doing, what would help most, time per day, when you practise, experience, how you practise), each showing the current answer and changeable in place. These were seven rows in Settings.
- **Settings, behind the gear.** `lib/home/settings_tab.dart`: the profile and plan cards, then Account (edit profile, change password, restore purchases), Preferences (reminders, journal and mood lock, health, appearance, language, calm visuals), Legal, and log out and delete account. The plan rows, the Support group and the Downloads row are gone from here; each is on You.
- **Shared.** `lib/support/support_actions.dart` holds "contact us" and "rate the app", which Settings used to own.
- **For looking at it.** `flutter test test/preview_phase3.dart` renders Therapy in seven states, You, My plan and Settings, light and dark, to `build/phase3/`; pictures are in `docs/design/phase3/`.

Left for phase 5: the request sheet, the therapist profile and the call screen keep their old look; `TherapyArt` and `TherapyBookedArt` are no longer used by the app.

### Phase 4: built 26 December 2026

Approved in advance. What changed for someone new: six screens between opening the app and Today, where there were ten.

1. **Welcome.** `lib/auth/intro_screen.dart`: the mark, "Welcome to MindPillars", "You're not alone", three promises each with its drawing (one small thing a day; help for the hard moments; a person when you want one), then Create an account, Apple, Google and Log in. It stands where the old intro, the welcome and the six-card feature list stood.
2. **Create account.** Unchanged, with its confirm-and-resend step.
3. **How are you feeling these days, and what would help.** `lib/onboarding/checkin_screen.dart`: greets by name, four answers as cards, the reasons as pills; the first one picked leads the plan, and says so.
4. **Your routine.** `lib/onboarding/routine_screen.dart`: the four routine questions are still asked (time a day, when, experience, listening or doing; the plan and the recommendations use all four), but as pills on one screen: four taps, each answer explaining itself in a line once picked.
5. **Your first week.** `lib/onboarding/plan_screen.dart`: the plan, and inside it the two things that were screens of their own.
   - **The reminder.** "Remind me at 7:00 PM", at the time they picked, with its switch, on unless they turn it off. Starting the plan with it on is when the phone asks about notifications; a yes switches that one reminder on. With it off the phone is not asked here, and Today asks once on first opening, as it does for anyone never asked, so booked sessions can still notify.
   - **A person, for a hard week.** Someone who answered "Struggling" or "In a dark place" used to get a whole screen offering therapy before their plan. Now the plan itself says "You don't have to do this alone": that licensed therapists hold sessions here, that nothing is booked now, and "I'd like that" to be remembered. The crisis line stays under the button. No price is shown here; the Therapy tab shows it for their country.
6. **Premium offer.** `lib/onboarding/paywall_screen.dart`: opens on their plan by name, "Day 1 is free: Wind-down plan" and how many of the plan's sessions need Premium, then the prices and the trial day by day. The way on without paying reads "Start with Day 1, free" (only when the plan's first session really is free; otherwise "Continue with Free"). After it comes Today, with nothing in between: the notifications screen that used to follow is gone, its question asked in step 5.

Also:

- Three dots (how you are, your routine, your plan) instead of five, and a back button on the routine and the plan to change an answer.
- `OnboardingScaffold`, `OnboardingHeading` and `OnboardingChoiceCard` (`lib/onboarding/onboarding_ui.dart`) use the design system's type, spacing and radii; the four-colour stripe is on the welcome only.
- The plan's last line said answers could be changed in "Settings → Your plan"; since phase 3 that is "My plan, on the You tab", and it says so.
- A long pill (`TagPill`) wraps inside itself on a narrow phone or in large text instead of running off the edge.
- Removed: `welcome_screen.dart`, `features_screen.dart`, `therapy_offer_screen.dart`, `notifications_screen.dart`. Their strings are still in the language files, unused, for phase 5 to clear.
- **For looking at it.** `flutter test test/preview_phase4.dart` renders the six screens, light and dark, to `build/phase4/`; pictures are in `docs/design/phase4/`. On a device that is signed in, a debug build made with `--dart-define=FIRST_RUN=welcome` (or `checkin`, `routine`, `plan`, `premium`) opens that screen after the splash.

Not changed: Today shows day 1 of the course the plan started. A plan with no course (five sessions) starts Today from the same answers, but Today is not told which session the plan called "Start here", so the two can differ.

### Phase 5: built 26 December 2026

Approved in advance. The sweep: every screen behind the four tabs brought to the same header, type, shapes and colour rules, then checked small, large, dark, in other languages and on Android.

**One look on the inner screens**

- **One header.** A round back button, the title large and left, one line under it. The four-colour stripe is gone from 23 inner screens; it stays on the splash, the welcome, log in and sign up, and the You header. Two of the 23, the FAQ and the legal pages, also lost their centred app bar for the same header.
- **Six type sizes.** 320 hand-set sizes (9.5 to 32, in half points) moved onto 28, 22, 17, 15, 13 and 12. Nothing in the app is set smaller than 12 now. Timers and counters keep their large numerals.
- **Corners.** 16 for cards, rows and fields, 24 for hero cards; the in-between 13, 14, 18 and 22 are gone. Chips, bars and small marks keep their own.
- **One margin.** 20 from the edge on every screen; the inner screens were at 28, the first run at 24.
- **Buttons are pills.** The main button on every screen, the Apple and Google buttons and the outlined buttons, on both phones, 52 high.
- **One colour per pillar.** Journal's rows are all red, Meditate's all blue, sounds all yellow. Before, breathing exercises were blue, yellow, ink and red by turn and each sound took the colour of its category. A row is a plain card with its icon in the pillar's tint; the tint fills the card only for the one that is playing.
- **One lock.** Recovery's locked cards showed a padlock on the left and the lock mark on the right; now the mark alone.
- The background picker opens as tall as what is in it (larger text overran the sheet).

**Words**

- "the Home screen" in three strings (the CBT footnote and the two empty mood-history lines) now says the Today tab, in all five languages.
- 68 strings the redesign left with nothing showing them were removed from all five language files (the old welcome, feature list, notifications and therapy-offer screens, the old Home shortcuts and Explore shelves). Three unused strings that were already unused on main were left alone.
- `assets/explore/` (eight pictures from the old Explore shelves, nothing shows them) is out of the app.

**Checked**

- `flutter analyze` clean; `flutter test`: 924 pass. The overflow test draws every screen at six phone sizes, with text at 130%, and in Slide Over; it passes.
- `flutter test test/preview_phase5.dart` draws 26 inner screens light and dark to `build/phase5/`, among them a small phone with large text, German, French, Spanish and an iPad. Pictures are in `docs/design/phase5/`. Chinese is not drawn there: the preview's font has no Chinese, a phone's does.
- **iPhone simulator** (iPhone 18 Pro): Today, light and dark, from a build with no preview settings.
- **Android emulator** (the `ux_review` device): Today, Explore, the Meditate page, Therapy, You and Journal & mood by tapping through, and Today in dark.
- Dark mode: every picture above has its dark twin in `build/phase5/`.

**For the stores** (`docs/design/STORE_LISTING.md`)

- Listing copy for MindPillars, App Store and Play, with character counts. Nothing was sent to either store.
- The icon at 1024 and 512 in `docs/design/store/`.
- The eight store pictures: `flutter test test/preview_store_listing.dart` draws them from the real screens, so they show the redesign already. Small copies in `docs/design/phase5/store/`.

**Left as it was, on purpose**

- **Step-by-step tools** (thought record, grounding, the other toolkit exercises, the breathing and meditation players) keep a small centred title: they are a flow, not a page. They took the type, shapes and buttons.
- **The care team's and therapists' screens** keep their app bar and tabs; only staff see them.
- **Sounds and exercise names stay in English** in the other languages, as before; the other languages are still offered in debug builds only.
- **"Good evening" at 2 am** and **"Deep focus" under "Can't sleep?"** for someone on the free plan who has turned the other free picks down: the second is the catalog's own tagging of that sound (it is marked for sleep and for night), not the screen's.

### After phase 5: the Wellbeing page and its sounds, built 26 December 2026

Asked for after the sweep: "we have a lot of sounds, could we make it easier for the user to find them". There are 29 (7 for sleep, 11 for focus, 11 for calm). Before, the Wellbeing page showed the first four in a list and the library was one long column in catalogue order, with a filter row and no search.

**The Wellbeing page**

- **Three doors, one per mood**: Sleep, Focus, Calm, each with its count. A door opens the library already on that mood.
- **Recently played**, once something has been: the last six, newest first, kept on the phone with the account's other personal data (put away when someone else signs in, removed when the account is deleted).
- **Good for this morning / this afternoon / this evening / tonight**: up to six that suit the hour. Focus by day, calm in the evening, sleep at night; what is free comes first for someone on the free plan; a piece the catalogue tags for another part of the day is left out (the sleep group holds one tagged for the morning).
- "See all" opens the whole library.

**The library**

- **Search** by name, description or mood, at the top.
- **Chips**: All, Sleep, Focus, Calm and Saved.
- **A grid of tiles**, two across on a phone, up to four on an iPad, in place of the column of rows. Each tile is the sound's own wave, its icon, its name, its mood and "New" when it is.
- **Play on the tile.** The round button starts and pauses the sound where it is; the rest of the tile opens the player. A locked sound has the lock where the button would be and opens the Premium sheet.
- **Groups under All**: Recently played, Free to play (free plan only), then the three moods with their counts.
- **A bar for what is playing** floats at the foot: name, pause, stop, and a tap opens the player. It replaces the "Stop sound" button at the end of the list.
- **Saved**: the player has the heart the other content has; the Saved chip lists them.
- Nothing moves when a sound starts. What was just played is in "Recently played" the next time the page is opened, not under the finger that started it.

**Underneath**

- A sound opened from the library is counted like every other piece of content (it was opened by hand before, and missed the usage count and the "opened" metric).
- The wave is drawn by one painter for the tile and the player. Sounds laid under a meditation are not counted as played.
- The pillar header keeps a long title's words whole on a small phone with large text ("Wellbeing" broke after "Wellb").

**Checked**

- `flutter analyze` clean; `flutter test`: 937 pass.
- `flutter test test/preview_wellbeing.dart` draws 17 states light and dark to `build/wellbeing/`: the page by morning and by night, played and Premium; the library whole, on one mood, searched, nothing found, nothing saved, playing; a 320-point phone with text at 130%; an iPad; French and German. Pictures are in `docs/design/wellbeing/`.
- **Android emulator** (the `ux_review` device, free plan): the page, a sound started from its row, the Sleep door, a search for "rain", the whole library, a sound started and stopped from the bar.

**For the catalogue, not the app**

- **Nothing for sleep is free in this build.** The three free sounds are Deep focus, Clean code and Meditation. The content files already mark Rainfall and White noise free (corrected on 25 December); the copy of the catalogue bundled in the app is from 24 December and still locks both. Until the catalogue is published and bundled again, someone on the free plan who opens the Sleep door sees seven locks.
- The Premium sheet said "Free includes one sound to try" when three are free. Fixed with the Meditate work below: the sheet now counts them.
- 13 of the 16 sounds added on 24 December have their name as their description, and a few have odd icons (a checklist for Clean code).
- 16 of 29 carry "New" until mid-January, which is most of the Focus and Calm groups.
- A filter by kind (rain and nature, noise, music) needs a field the catalogue does not have: one more box in the admin editor, and the same rule in its checker.

## After phase 5: the Meditate page and its sessions, built 26 December 2026

The next page from the same list of improvements. There are 20 sessions: 12 meditations and 8 breathing exercises. Before, the Meditate page had two shelves, each showing its first four as rows, and the library was one column of 8 breathing cards and then 12 meditation cards, with no search, no filter and no way to save one from the list.

**The Meditate page**

- **One shelf, "Meditations & breathing"**, in place of the two.
- **A door for each thing people come for**: Can't sleep, Anxious, Feeling low, Stressed, Angry, Focus, each with its count. A need gets a door when at least three sessions answer it, six doors at most, and the reasons the person gave at sign-up come first. A door opens the library already on that need.
- **Your recent sessions**, once something has been opened: the last six, newest first, each once.
- **Good for this morning / this afternoon / this evening / tonight**: up to six that suit the hour. A session made for another part of the day is left out (no "Morning grounding" at night), and what is free comes first for someone on the free plan.
- "See all" opens the whole library.
- **"Start here" is now Box breathing** for someone whose reasons match nothing in particular. It was Morning grounding: the two kinds share a shelf now, and breathing comes first in the catalogue.

**The library**

- **Search** by name, description, kind or need, at the top. A search for a need ("angry") labels the results with it.
- **Chips**: All, the same needs as the doors, and Saved.
- **A grid of tiles**, two across on a phone, up to four on an iPad. Each tile has the session's icon, a lock on the icon when it needs Premium, a heart to save it, its name, and a line such as "8 min · Anxious". That line wraps to a second row when the label is long or the text is large.
- **A breathing tile draws its rhythm**: in, hold, out, hold as one line, so 4-7-8 looks different from Box breathing before either is opened.
- **Groups under All**: Your recent sessions, Free to try (free plan only), then Under 5 min, 5–10 min and Over 10 min with their counts. On one need, the same three lengths.

**Underneath**

- The search field, the group heading, the door and the row of tiles are now shared by the sounds and the sessions (`lib/discover/library_widgets.dart`); the sounds screens were moved onto them and look the same.
- The list of what someone started on this phone is now kept with the account's other personal data: put away when someone else signs in, removed when the account is deleted. It was not on that list before.
- **The sounds Premium sheet counts** what the catalogue leaves free ("Free includes 3 sounds to try") in place of a sentence that said one.
- Eight strings the old library used are gone from all five languages.

**Checked**

- `flutter analyze` clean; `flutter test`: 953 pass, none failing. In one earlier full run the storage-screen test in `test/downloads_test.dart` failed and then passed on its own, as it has before this work.
- New tests in `test/sessions_test.dart` and `test/explore_test.dart`: the doors and their counts, the hour's row, the recent row, the groups by length, search, Saved, locks, the rhythm on a breathing tile, and a 320-point phone at 130% text where no tile's line is cut short (that test fails when the line is held to one row).
- `flutter test test/preview_meditate.dart` draws 17 states light and dark to `build/meditate/`. Pictures are in `docs/design/meditate/`.
- **Android emulator** (the `ux_review` device, free plan): the page with its doors, a recent session and the afternoon's row; the Can't sleep door and the library on it; a locked session and its Premium sheet; a search for "angry"; then a locked sound on the Wellbeing page, whose sheet says three. Starting a free session was not tapped on the device; tests cover it.

**For the catalogue, not the app**

- **Two of the 20 are free**: Box breathing and Morning grounding. "Free to try" is a short group. The Anxious, Stressed and Focus doors hold one or both of them; Can't sleep, Feeling low and Angry open on locks only.
- None of the 12 meditations has a recorded voice.

## The pillars as characters: Welcome, Today and Explore, built 26 December 2026

The owner sent a fluted Ionic column and a board of Headspace design, and asked for four of that pillar in different colours and for marketing in that style. Four boards were drawn (`docs/design/headspace_look/`) and answered the same day:

| Board | Answer |
| --- | --- |
| 1. The pillar | B: soft and rounded, with a face on each |
| 2. The colours | The logo's four, brighter |
| 3. The app | Approved; Welcome, Today and Explore first, then the rest after a look |
| 4. Marketing | App Store and Play pictures, social posts and a poster, a new app icon and logo. Not the website |

The icon answer replaces the four glass columns chosen on 25 December. Everything is drawn from scratch: the pinned column is a paid stock picture, and Headspace's characters are its own.

**Built**

- **The four pillars.** `assets/pillars/` (about 30 KB each), rendered from `docs/design/headspace_look/column.py` with Blender. Journal looks at you, Meditate has its eyes closed, Recovery is steady, Wellbeing is laughing. In dark mode Recovery is off-white, as in the logo. `PillarFigure` and `PillarPeek` in `lib/design/pillar_figure.dart`.
- **Welcome.** The four in front of the sun, "You're not alone", one line, Get started and I have an account. Apple and Google moved one tap on: both are on the sign-up and log-in pages. The three promises are gone from it.
- **Today.** A sky behind the date and greeting, up under the status bar: yellow by day, coral from six, navy from nine and always in dark mode. The pillar of today's practice stands in it, and another on the practice card. After a low check-in, or in a hard time, the laughing one is never shown.
- **Explore.** Each door is a light field of its colour with its pillar looking up from the foot.
- **Colour.** The red, blue, ink and yellow of cards are brighter everywhere, and each pillar has a third strength, `wash`, for its door. Every pair of text and fill still clears 4.5:1.

**To look at it.** `flutter test test/preview_headspace.dart` draws 15 states light and dark to `build/headspace/`. In a debug build, Settings, Design gallery, "Open the welcome screen" shows Welcome to someone signed in.

The owner approved the three screens on 26 December.

### The rest of the app, built 26 December 2026

One piece makes every page top: `SkyHeader` (and `SkyPage`, the scrolling page under it) in `lib/design/sky_header.dart`. Today uses the same sky.

| Where | What |
| --- | --- |
| Pillar pages, and the Meditations, Sounds, Journal & mood and Recovery pages | A sky in the pillar's light colour, with that pillar looking up from behind the page |
| Therapy | Two of them side by side on a first visit; one that listens once there is a request |
| You | Name, plan and settings on the sky, all four along its foot (the stripe is gone) |
| Sign up, log in, password | The welcome screen's sky and four |
| First run | A pillar for each step: Meditate, Recovery, then the one the plan leans on (in a hard time never the laughing one). The four answers have the check-in's faces |
| Premium | The day's sky and the pillar that looks at you |
| Today at night | A fifth, pale one, asleep (`assets/pillars/asleep.webp`) |
| Splash | The sun comes up and the four rise in front of it, leading into Welcome. The launch window is the same blue on both platforms |
| Lock, app switcher, empty pages | A pillar in a circle, or the four |

**Left plain on purpose:** crisis help, the safety plan, reading pages, settings and the long lists. Explore keeps the plain top the owner approved.

**Taken out:** the code-drawn people (`illustration.dart`), and the seven strings of the old welcome.

**Launch screen on iPhone.** iOS keeps the old cream launch picture until the version number changes or the phone restarts.

### Marketing, built 26 December 2026

| What | Where | Made with |
| --- | --- | --- |
| Eight store pictures in three sizes (iPhone 1290 × 2796, iPad 2064 × 2752, Play 1080 × 1920) and Play's banner (1024 × 500) | `6_store.png` | `flutter test test/preview_store_listing.dart` |
| Four posts, each square and as a story, and the poster at A3 | `7_posts.png` | `flutter test test/preview_posts.dart` |
| Four options for the icon and logo | `5_icon_options.png` | |

The pictures are in `docs/design/headspace_look/`; the pillars at print size are in its `print/` folder. The phones in the store pictures show the app's real screens. The stores refuse pictures with a transparency channel, and the tools write one: flatten them before uploading. They show the new design, so they go up with the release that has it, not before.

For the icon, `column.py` takes one more number, which draws the face larger and right under the capital: at the size of a home screen the usual face is lost.

The owner approved all of the marketing on 26 December, and chose icon A.

### The icon and logo, built 26 December 2026

The Meditate pillar, eyes closed, in front of the sun (`8_icon.png`). It replaces the four glass columns, and `lib/design/pillars_mark.dart` is gone.

| Where | What |
| --- | --- |
| iPhone, iOS 26 and later | `ios/Runner/AppIcon.icon`: a ground, the sun and the pillar as layers, with day, night and tinted versions. The glass effect is off, so that the pillar keeps its clay |
| Older iPhones, web, macOS, Windows | Flat pictures of the same |
| Android | Its own framing, smaller, so that a circle clears the pillar's corners; and a one-colour version for themed icons |
| Stores and logo | `build/brand_icons/`: 1024 and 512 pixels, and the icon with the name beside it for light and dark grounds |

To make them again: `flutter test test/export_brand_icons.dart`, then `dart run flutter_launcher_icons`.

**Looked at:** the iPhone simulator's home screen, and an Android 17 emulator (app list, launch screen, all four tabs and a pillar page, light and dark).

## Kept as it is

- Every feature, the backend and the recommendation logic.
- The iPhone-native behaviours built on `ios-native-look` (sheets, menus, banners), restyled to match.
- Paper and Navy as the base colours.

## Noticed, outside this plan

- Cards are not enabled in Paystack, so sessions can only be paid for by M-Pesa or Airtel Money. Since phase 3 the app says so to people elsewhere and takes their request to be told; switching cards on is still to do.
- Meditations have no voice narration.
