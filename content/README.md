# Content

The easy way to add or change content is the admin page,
`https://yournotalone-admin.reaganprezzo.workers.dev` (its own repository,
[yournotalone-admin](https://github.com/Reagandennis/yournotalone-admin)):
a form, an upload and a publish button. Everything below is
what it writes, for when you want to work on the files directly.

Everything the app offers, as data: one YAML file per item in `items/`, one
per course in `courses/`, and the allowed tags in `vocab.yaml`. Design:
`docs/backend-design.md` §4 and §8.

## This folder is the source of truth

Every screen reads the catalogue built from these files: Home, Explore,
search, the Sounds tab, the meditations and breathing hub, the journal
prompts and the CBT, Sleep and Stress reads. Add or change content here,
then:

```
(cd tools/content && npm run check)   # validate
```

and publish (`tools/content/README.md`) so installed apps get it without
an update. Don't commit an `assets/catalog/bundled.json` built on your
machine: its media keys are hashes of your machine's encodes, which may not
be what was uploaded. The content workflow rewrites it from what production
serves after each production publish (`npm run bundle`).

An item's audio (`body.audio`, `body.narration`) is a path relative to the
repo under `assets/` (bundled with the app) or directly in `Sounds/` (the
original recordings, kept in R2 and listed in `masters.json`); no `..` and
no absolute paths.

The Dart catalogues in `lib/` (`soundsCatalog`, `meditations`, …) are a
frozen fallback, used only by tests built with
`--dart-define=CATALOG_SNAPSHOT=false`. Don't add content there.
`test/content_snapshot_test.dart` only checks that what the app links to
by id (HALT, toolkit links, native screens, courses) is still here.

Where a new item shows:

- A lesson goes under the CBT, Sleep or Stress hub by its `accent`: `cbt`,
  `sleep` or `stress`.
- A prompt goes under its `body.group` heading in the journal hub
  (`Everyday`, `Hard days`, `Looking back`, `Recovery`, `Before sleep`);
  any other group goes under `Everyday`.
- A meditation of kind `meditation` is on the meditations hub; a breathing
  item on the breathing row; a sound on the Sounds tab under its
  `body.category`.
- Practice history is kept against the id: the part after `kind:` for an
  older `kind:Title` id, otherwise the whole id. So never change an id.

## Rules the checker enforces (`cd tools/content && npm run check`)

- **Never change an `id`.** Saves, course days and practice history point
  at it. To retitle an item, change `text.en.title` and keep the id. New
  items get a short slug id (`morning-reset`).
- `kind` is where the item is listed. `body.type` is what the item is:
  breathing, meditation, sound, prompt, lesson, or `native`. A `native`
  item is a screen built into the app and only gets its tags from here.
- Every item needs at least one need. Tags must come from `vocab.yaml`.
  Icons must come from `lib/content/content_icons.dart`.
- Three optional tags feed the recommendation safety rules (design §5) and
  exist only here, not in Dart:
  - `intensity`: `gentle`, `moderate` or `deep`. Deep items dig into
    what's hard (worst-case writing, thought records). The app reads it
    from the catalogue (`deepContent` in `lib/discover/content_tags.dart`),
    so a change reaches the app without an update; the built-in fallback
    list there only matters with no catalogue, and a test keeps it in
    step.
  - `calmingSafe: true`: allowed straight after an awful or low check-in.
    Never on a `deep` item or one for `good`. Tag conservatively: breathing
    without long holds, grounding, soft sounds.
  - `support: true`: crisis and support content. Must be free; never
    ranked down.
- `order` sets the position in lists. Use gaps of 10 so there's room to
  slot items in later.
- `status` is `published`, `draft` or `retired`. Drafts and retired items
  are left out of the snapshot. A published course can't include a day
  that isn't published.
- Translations go under `text.fr`, `text.de`, `text.es` and
  `text.zh-Hans`, with the same fields as `text.en` and lists of the same
  length. See "Translations" below.
- A meditation needs one prompt line for each `promptAt` time, in every
  language.

## Translations

Every item, course and background has a draft in French, German, Spanish
and Simplified Chinese, marked `reviewed: false`:

```yaml
text:
  en:
    title: "Box breathing"
    blurb: "Even sides, steady mind — used by athletes and navy divers alike."
  fr:
    title: "Respiration carrée"
    blurb: "Des côtés égaux, un esprit stable — …"
    reviewed: false
```

- The snapshot carries every translation with its `reviewed` flag. The app
  shows a reviewed one to anyone using the app in that language. It shows
  an unreviewed one only in a build with drafts on (debug, or
  `--dart-define=L10N_DRAFTS=true`, the same switch as the UI drafts in
  `lib/l10n/README.md`). Otherwise it shows English, marked "EN".
- Search finds an item by its English text as well as the shown language.
- Meditation recordings are English, so a meditation shown in another
  language runs on its text without the voice.
- The registers match the UI strings: French *tu*, German *du*, Spanish
  *tú* (neutral, international), Chinese 你. Use the terms the ARB files
  already use (TCC, KVT, pièges de la pensée, Denkfallen, 思维陷阱 …).
- To draft new items: `cd tools/content && npm run translate -- <id> --to
  fr,de,es,zh-Hans` (or `--all`). It asks Claude, needs
  `ANTHROPIC_API_KEY`, and writes `reviewed: false`. It never overwrites a
  locale that's there.

### Reviewing a language

1. Build with `CATALOG_SNAPSHOT=true` and `L10N_DRAFTS=true`, set the app
   to the language and go through the content: titles in lists, lessons,
   meditations, journal prompt starters and course notes.
2. Edit `text.<locale>` in the YAML directly. Keep the fields and the
   number of lines; `npm run check` says if they drift. The build from
   step 1 still shows the old wording: the app only has text that has been
   published.
3. To read an edit in the app before committing it, publish it to staging
   and check it in a staging build (`tools/content/README.md`, "Workflow:
   staging first"). Don't commit an `assets/catalog/bundled.json` built on
   your machine: a local encode can name media that were never uploaded.
4. Flip `reviewed: false` to `true` for each item read and commit the
   YAML. The next production publish updates `assets/catalog/bundled.json`.

## Backgrounds

`backgrounds/` holds the animated scenes behind the sound player and the
meditation and breathing screens (design: `docs/backend-design.md` §7).
Each one picks a code-drawn engine in the app (`waves`, `aurora`,
`particles` or `gradient`) and tunes it, so a new background is just a
file here: nothing is downloaded and it works offline.

```yaml
id: dusk-waves
status: published
order: 20
engine: waves
defaultFor: [sound]          # optional: kinds that open with it
params:
  palette: ["#5E8BDD", "#3764CD", "#1A2238"]   # 2–6 colours, back to front
  speed: 0.8                 # 1 is the engine's usual pace
  density: 1                 # 1 is its usual amount
  seed: 7                    # moves things around
  intensity: 0.8             # optional, 0–1
text:
  en:
    title: Dusk waves
```

- Keep palettes calm and low in contrast: the app draws them faintly over
  the page, and text sits on top.
- An item can prefer one with `background: <id>`; otherwise it gets its
  kind's `defaultFor`. A kind can have only one default.

Publishing to R2 is covered in `tools/content/README.md`.

Crisis helplines are country-keyed and live in the app, not here; their
review checklist is `HELPLINES.md`.
