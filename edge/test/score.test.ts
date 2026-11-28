/// <reference types="vite/client" />
import { describe, expect, it } from 'vitest';
import { parseSnapshot } from '../src/catalog';
import {
  COURSE_CAP, isCalmingSafe, recommend, REASONS, TOP, type ScoreCatalog, type ScoreItem, type Signals,
} from '../src/recommend/score';
import bundled from '../../assets/catalog/bundled.json';
import catalogJson from './fixtures/recommendations/catalog.json';

// Shared fixtures: input -> exact expected output. A Dart port can run the
// same files.
const fixtures = import.meta.glob<{ description: string; signals: Signals; expected: unknown }>(
  './fixtures/recommendations/*.json',
  { eager: true, import: 'default' },
);
const fixture = catalogJson as ScoreCatalog;
const real = parseSnapshot(bundled, 0, 'catalog/bundled.json').scoring;

const NIGHT = { now: '2026-11-02T18:30:00Z', localTime: '2026-11-02T21:30' };
const AWFUL = { lastMood: 0, lastMoodAt: '2026-11-02T18:00:00Z' };
const LOW = { lastMood: 1, lastMoodAt: '2026-11-02T17:45:00Z' };

const ids = (r: { items: { id: string }[] }) => r.items.map((x) => x.id);
const byId = (c: ScoreCatalog) => new Map(c.items.map((i) => [i.id, i]));

function itemsOf(c: ScoreCatalog, s: Signals): ScoreItem[] {
  const map = byId(c);
  return recommend(c, s).items.map((x) => map.get(x.id)!);
}

describe('fixtures', () => {
  const cases = Object.entries(fixtures).filter(([path]) => !path.endsWith('/catalog.json'));

  it('has cases', () => expect(cases.length).toBeGreaterThanOrEqual(10));

  for (const [path, c] of cases) {
    it(`${path.split('/').pop()}: ${c.description}`, () => {
      expect(recommend(fixture, c.signals)).toEqual(c.expected);
    });
  }
});

describe('safety (design §5, §9)', () => {
  for (const [name, catalog] of [['fixture', fixture], ['bundled', real]] as const) {
    for (const [mood, signals] of [['awful', AWFUL], ['low', LOW]] as const) {
      for (const premium of [false, true]) {
        const s: Signals = { ...NIGHT, ...signals, premium, limit: 20 };
        const label = `${name}, ${mood}, ${premium ? 'premium' : 'free'}`;

        it(`${label}: the first item is a panic or grounding item`, () => {
          const first = itemsOf(catalog, s)[0];
          expect(first.calmingSafe).toBe(true);
          expect(first.needs).toContain('panic');
          expect(recommend(catalog, s).items[0]).toMatchObject({ reason: REASONS.lead, reasonKey: 'lead' });
        });

        it(`${label}: only calmingSafe items, nothing deep or for feeling good`, () => {
          const items = itemsOf(catalog, s);
          expect(items.length).toBeGreaterThan(0);
          for (const item of items) {
            expect(isCalmingSafe(item), item.id).toBe(true);
            expect(item.intensity, item.id).not.toBe('deep');
            if (!item.support) expect(item.needs, item.id).not.toContain('good');
          }
        });
      }
    }
  }

  it('a free user is led by a free grounding item when there is one', () => {
    const first = itemsOf(fixture, { ...NIGHT, ...AWFUL, premium: false })[0];
    expect(first.premium).toBe(false);
    const firstReal = itemsOf(real, { ...NIGHT, ...AWFUL, premium: false })[0];
    expect(firstReal.premium).toBe(false);
  });

  it('support items come straight after the lead', () => {
    const r = recommend(fixture, { ...NIGHT, ...AWFUL, premium: true });
    expect(r.items[1]).toEqual({ id: 'support-crisis-lines', reason: REASONS.support, reasonKey: 'support' });
  });

  it('the rules lapse 2 hours after the check-in', () => {
    const at = (h: number) => new Date(Date.parse(NIGHT.now) - h * 3_600_000).toISOString();
    const safe = itemsOf(fixture, { ...NIGHT, lastMood: 0, lastMoodAt: at(1.9), premium: true });
    expect(safe.every(isCalmingSafe)).toBe(true);
    const later = itemsOf(fixture, { ...NIGHT, lastMood: 0, lastMoodAt: at(2.1), premium: true, limit: 20 });
    expect(later.every(isCalmingSafe)).toBe(false);
  });

  it('a mood with no time counts as recent; okay or better never triggers', () => {
    expect(itemsOf(fixture, { ...NIGHT, lastMood: 1, premium: true }).every(isCalmingSafe)).toBe(true);
    const okay = itemsOf(fixture, { ...NIGHT, lastMood: 2, lastMoodAt: AWFUL.lastMoodAt, premium: true, limit: 20 });
    expect(okay.every(isCalmingSafe)).toBe(false);
  });

  it('a course day that is not calmingSafe is skipped in safe mode', () => {
    const r = recommend(fixture, { ...NIGHT, ...AWFUL, premium: true, course: { id: 'anxiety7', day: 2 }, limit: 20 });
    expect(ids(r)).not.toContain('tool:Thought record');
  });
});

describe('crisis and support items', () => {
  const lockedSupport: ScoreCatalog = {
    ...fixture,
    items: fixture.items.map((i) => (i.support ? { ...i, premium: true } : i)),
  };

  it('are never locked: they never take a premium slot from a free user', () => {
    // Even mislabelled premium, the support item doesn't count towards the cap.
    const items = itemsOf(lockedSupport, { ...NIGHT, ...AWFUL, premium: false });
    const locked = items.filter((i) => i.premium && !i.support);
    expect(locked.length).toBeLessThanOrEqual(2);
    expect(items.some((i) => i.support)).toBe(true);
  });

  it('every support item in the content is free', () => {
    for (const item of real.items.filter((i) => i.support)) expect(item.premium, item.id).toBe(false);
  });

  it('are never ranked down by "felt worse" or "done recently"', () => {
    const base: Signals = { ...NIGHT, premium: true, goals: ['low'], limit: 20 };
    const plain = ids(recommend(fixture, base)).indexOf('support-crisis-lines');
    const penalised = ids(
      recommend(fixture, {
        ...base,
        feelings: [{ id: 'support-crisis-lines', feeling: -1, at: '2026-11-02T10:00:00Z' }],
        sessions: [{ id: 'support-crisis-lines', at: '2026-11-02T18:00:00Z' }],
      }),
    ).indexOf('support-crisis-lines');
    // Its own penalties are skipped; others sharing its needs may drop.
    expect(plain).toBeGreaterThanOrEqual(0);
    expect(penalised).toBeLessThanOrEqual(plain);
  });
});

describe('caps on the top 6', () => {
  const signalSets: Signals[] = [
    { ...NIGHT, premium: true },
    { ...NIGHT, premium: false, goals: ['sleep', 'anxious'] },
    { now: '2026-11-02T05:00:00Z', localTime: '2026-11-02T08:00', premium: true, goals: ['stressed', 'low'], opensByKind: { meditation: 9 } },
    { ...NIGHT, premium: false, goals: ['sleep'], popularity: { 'sound:Rainfall': 50, 'sound:Pink noise': 40, 'sound:Fireside': 30 } },
    { ...NIGHT, ...AWFUL, premium: false },
  ];

  for (const [name, catalog] of [['fixture', fixture], ['bundled', real]] as const) {
    signalSets.forEach((s, n) => {
      const top = itemsOf(catalog, { ...s, limit: 12 }).slice(0, TOP);

      it(`${name} #${n}: at most 2 of one kind`, () => {
        const counts = new Map<string, number>();
        for (const i of top.filter((i) => !i.support)) counts.set(i.kind, (counts.get(i.kind) ?? 0) + 1);
        for (const [kind, count] of counts) expect(count, kind).toBeLessThanOrEqual(2);
      });

      it(`${name} #${n}: at most ${COURSE_CAP} from one course`, () => {
        for (const course of catalog.courses) {
          expect(top.filter((i) => course.days.includes(i.id)).length, course.id).toBeLessThanOrEqual(COURSE_CAP);
        }
      });

      for (const course of catalog.courses.slice(0, 3)) {
        it(`${name} #${n}: in ${course.id}, only its next day from it`, () => {
          const inCourse = itemsOf(catalog, { ...s, course: { id: course.id, day: 0 }, limit: 12 }).slice(0, TOP);
          expect(inCourse.filter((i) => course.days.includes(i.id)).length).toBeLessThanOrEqual(1);
        });
      }

      if (!s.premium) {
        it(`${name} #${n}: a free user sees at most 2 premium items`, () => {
          expect(top.filter((i) => i.premium && !i.support).length).toBeLessThanOrEqual(2);
        });
      }
    });
  }

  it('a premium user has no premium cap', () => {
    const top = itemsOf(fixture, { ...NIGHT, premium: true, goals: ['sleep', 'anxious'] });
    expect(top.filter((i) => i.premium).length).toBeGreaterThan(2);
  });

  it('items held back by a cap can follow the top 6', () => {
    const r = itemsOf(fixture, { ...NIGHT, premium: false, goals: ['sleep', 'anxious'], limit: 12 });
    expect(r.length).toBe(12);
    expect(r.slice(TOP).filter((i) => i.premium).length).toBeGreaterThan(0);
  });
});

describe('scoring', () => {
  it('puts the course in progress first, with its day', () => {
    const r = recommend(fixture, { ...NIGHT, premium: true, course: { id: 'sleep7', day: 1 } });
    expect(r.items[0]).toEqual({
      id: 'meditation:Body scan',
      reason: 'Day 2 of 7 days to better sleep',
      reasonKey: 'course',
      reasonArgs: { course: 'sleep7', day: 2 },
    });
  });

  it('ignores an unknown course or a day out of range', () => {
    const plain = recommend(fixture, { ...NIGHT, premium: true });
    expect(recommend(fixture, { ...NIGHT, premium: true, course: { id: 'nope', day: 0 } })).toEqual(plain);
    expect(recommend(fixture, { ...NIGHT, premium: true, course: { id: 'sleep7', day: 9 } })).toEqual(plain);
  });

  it('names the item that felt better', () => {
    const r = recommend(fixture, {
      ...NIGHT,
      premium: true,
      feelings: [{ id: 'tool:Physiological sigh', feeling: 1, at: '2026-11-01T10:00:00Z' }],
      limit: 20,
    });
    expect(r.items.find((x) => x.id === 'breathing:Box breathing')).toMatchObject({
      reason: 'Because you felt better after Physiological sigh',
      reasonKey: 'feltBetter',
      reasonArgs: { title: 'tool:Physiological sigh' },
    });
  });

  it('ignores feelings older than 90 days', () => {
    const plain = recommend(fixture, { ...NIGHT, premium: true });
    const old = recommend(fixture, {
      ...NIGHT,
      premium: true,
      feelings: [{ id: 'tool:Physiological sigh', feeling: 1, at: '2026-07-01T10:00:00Z' }],
    });
    expect(old).toEqual(plain);
  });

  it('ranks down what was finished in the last 24 hours', () => {
    const s: Signals = { ...NIGHT, premium: true, limit: 20 };
    const before = ids(recommend(fixture, s)).indexOf('meditation:Sleep wind-down');
    const after = ids(
      recommend(fixture, { ...s, sessions: [{ id: 'meditation:Sleep wind-down', at: '2026-11-02T12:00:00Z' }] }),
    ).indexOf('meditation:Sleep wind-down');
    expect(after).toBeGreaterThan(before);
  });

  it('is deterministic, and the shuffle changes by the day', () => {
    const s: Signals = { ...NIGHT, premium: true, limit: 20 };
    expect(recommend(real, s)).toEqual(recommend(real, s));
    const tomorrow = recommend(real, { ...s, localTime: '2026-11-03T21:30', now: '2026-11-03T18:30:00Z' });
    expect(ids(tomorrow)).not.toEqual(ids(recommend(real, s)));
  });

  it('respects the limit', () => {
    expect(recommend(real, { ...NIGHT, premium: true, limit: 3 }).items).toHaveLength(3);
    expect(recommend(real, { ...NIGHT, premium: true, limit: 99 }).items).toHaveLength(20);
    expect(recommend(real, { ...NIGHT, premium: true }).items).toHaveLength(6);
  });

  it('every reason is a non-empty line with a code', () => {
    for (const r of [
      recommend(real, { ...NIGHT, premium: false, limit: 20 }),
      recommend(real, { ...NIGHT, ...AWFUL, premium: false, limit: 20 }),
      recommend(real, { ...NIGHT, premium: true, goals: ['sleep'], course: { id: real.courses[0].id, day: 0 } }),
    ]) {
      for (const x of r.items) {
        expect(x.reason.length).toBeGreaterThan(0);
        expect(x.reasonKey).toMatch(/^[a-zA-Z]+$/);
      }
    }
  });

  it('reason arguments are ids, never English', () => {
    const items = new Set(real.items.map((i) => i.id));
    const courses = new Set(real.courses.map((c) => c.id));
    const r = recommend(real, {
      ...NIGHT,
      premium: true,
      goals: ['sleep'],
      course: { id: real.courses[0].id, day: 1 },
      feelings: real.items.slice(0, 5).map((i) => ({ id: i.id, feeling: 1, at: '2026-11-01T10:00:00Z' })),
      limit: 20,
    });
    for (const x of r.items) {
      const a = x.reasonArgs ?? {};
      if (x.reasonKey === 'feltBetter') expect(items.has(a.title as string), String(a.title)).toBe(true);
      if (x.reasonKey === 'course') expect(courses.has(a.course as string)).toBe(true);
      if (x.reasonKey === 'goal') expect(['sleep']).toContain(a.need);
      if (x.reasonKey === 'dayPart') expect(a.part).toBe('night');
    }
  });

  it('a course the person is not in is capped at 2, not 1', () => {
    const top = itemsOf(fixture, {
      now: '2026-11-02T16:30:00Z',
      localTime: '2026-11-02T19:30',
      premium: true,
      goals: ['sleep'],
      popularity: { 'breathing:4-7-8 calm': 120, 'meditation:Body scan': 110, 'meditation:Sleep wind-down': 100 },
    });
    const sleep7 = fixture.courses.find((c) => c.id === 'sleep7')!;
    expect(top.filter((i) => sleep7.days.includes(i.id))).toHaveLength(2);
  });
});

describe('v2: every pick has to earn its place', () => {
  const MORNING = { now: '2026-11-02T05:00:00Z', localTime: '2026-11-02T08:00' };
  const cold = (s: Partial<Signals>) => itemsOf(real, { ...MORNING, premium: false, limit: 20, ...s });

  for (const [name, catalog] of [['fixture', fixture], ['bundled', real]] as const) {
    for (const [when, time] of [['morning', MORNING], ['night', NIGHT]] as const) {
      it(`${name}, ${when}: nothing tagged for another part of the day`, () => {
        const part = when === 'morning' ? 'morning' : 'night';
        for (const item of itemsOf(catalog, { ...time, premium: true, limit: 20 })) {
          if (item.dayParts.length) expect(item.dayParts, item.id).toContain(part);
        }
      });
    }
  }

  it('a new user never gets urges, anger-only or recovery content, or deep work', () => {
    for (const time of [MORNING, NIGHT]) {
      for (const item of itemsOf(real, { ...time, premium: true, limit: 20 })) {
        expect(item.kind, item.id).not.toBe('recovery');
        expect(item.needs.every((n) => ['urges', 'angry', 'panic'].includes(n)), item.id).toBe(false);
        expect(item.intensity, item.id).not.toBe('deep');
      }
    }
  });

  it('a goal for urges lets recovery content in', () => {
    expect(cold({ goals: ['urges'] }).some((i) => i.kind === 'recovery')).toBe(true);
  });

  it('having done a recovery item lets recovery content in', () => {
    const items = cold({ sessions: [{ id: 'recovery:Urge surfing', at: '2026-10-20T10:00:00Z' }] });
    expect(items.some((i) => i.kind === 'recovery')).toBe(true);
  });

  it('sleep-only content waits for the evening unless sleep is a goal', () => {
    const sleepOnly = (i: ScoreItem) => i.needs.length > 0 && i.needs.every((n) => n === 'sleep');
    expect(cold({}).filter(sleepOnly)).toEqual([]);
    expect(cold({ goals: ['sleep'] }).some(sleepOnly)).toBe(true);
  });

  it('a free user gets free items in the first two places', () => {
    for (const goals of [[], ['sleep'], ['focus'], ['low', 'anxious']]) {
      for (const time of [MORNING, NIGHT]) {
        const items = itemsOf(real, { ...time, premium: false, goals });
        expect(items.slice(0, 2).map((i) => i.premium), JSON.stringify(goals)).toEqual([false, false]);
      }
    }
  });

  it('a new user still gets a full top 6', () => {
    for (const time of [MORNING, NIGHT]) {
      expect(recommend(real, { ...time, premium: false }).items).toHaveLength(TOP);
      expect(recommend(real, { ...time, premium: true }).items).toHaveLength(TOP);
    }
  });

  it('an okay-or-better check-in lifts reflection and good-day items', () => {
    const evening = { now: '2026-11-02T16:00:00Z', localTime: '2026-11-02T19:00', premium: true, limit: 6 };
    const good = itemsOf(real, { ...evening, lastMood: 4, lastMoodAt: '2026-11-02T15:00:00Z' });
    expect(good.some((i) => i.needs.includes('good'))).toBe(true);
  });
});

describe('v3: what onboarding and the device know', () => {
  const MORNING = { now: '2026-11-02T05:00:00Z', localTime: '2026-11-02T08:00' };
  const it_ = (
    id: string,
    kind: string,
    order: number,
    extra: Partial<ScoreItem> = {},
  ): ScoreItem => ({ id, kind, title: id, order, premium: false, needs: ['stressed'], dayParts: [], ...extra });
  const hand: ScoreCatalog = {
    items: [
      it_('meditation:Long', 'meditation', 1, { minutes: 12, calmingSafe: true }),
      it_('breathing:Short', 'breathing', 2, { minutes: 2, calmingSafe: true }),
      it_('tool:Deep', 'tool', 3, { minutes: 5, intensity: 'deep' }),
      it_('tool:Plain', 'tool', 4, { minutes: 3 }),
      it_('prompt:Write', 'prompt', 5),
      it_('lesson:Read', 'lesson', 6, { minutes: 3 }),
      it_('sound:Hum', 'sound', 7),
      it_('support:Lines', 'tool', 8, { needs: ['panic'], support: true, calmingSafe: true }),
    ],
    courses: [{ id: 'c1', title: 'Course', days: ['tool:Deep', 'tool:Plain'] }],
  };
  const base: Signals = { ...MORNING, premium: true, goals: ['stressed'], limit: 20 };
  const run = (s: Partial<Signals>, catalog = hand) => ids(recommend(catalog, { ...base, ...s }));
  const kindOf = (id: string) => id.slice(0, id.indexOf(':'));

  it('with none of the new fields, nothing changes from v2 (the fixtures above pass)', () => {
    expect(run({})).toContain('tool:Deep');
  });

  it.each([
    ['a struggling check-in', { checkin: 'struggling' }],
    ['a dark-place check-in', { checkin: 'dark_place' }],
    ['a low run of check-ins', { moodTrend: 'low' }],
    ['a falling run of check-ins', { moodTrend: 'falling' }],
    ['someone new', { experience: 'new' }],
    ['the holdout on a hard check-in', { checkin: 'struggling', personalise: false }],
  ] as [string, Partial<Signals>][])('gentle mode leaves deep work out: %s', (_name, s) => {
    expect(run(s)).not.toContain('tool:Deep');
  });

  it('a steady or rising check-in is not gentle mode', () => {
    expect(run({ checkin: 'steady', moodTrend: 'rising', experience: 'practised' })).toContain('tool:Deep');
  });

  it("gentle mode skips a deep course day; otherwise it leads", () => {
    expect(run({ course: { id: 'c1', day: 0 } })[0]).toBe('tool:Deep');
    expect(run({ course: { id: 'c1', day: 0 }, checkin: 'dark_place' })).not.toContain('tool:Deep');
  });

  it('a hard check-in lifts calming-safe items to the top', () => {
    expect(run({ checkin: 'struggling' }).slice(0, 2).sort()).toEqual(['breathing:Short', 'meditation:Long']);
  });

  it('longer than the time budget ranks down but stays', () => {
    const list = run({ timeBudget: 2 });
    expect(list).toContain('meditation:Long');
    for (const fits of ['breathing:Short', 'tool:Plain', 'prompt:Write', 'lesson:Read', 'sound:Hum']) {
      expect(list.indexOf(fits), fits).toBeLessThan(list.indexOf('meditation:Long'));
    }
    // A 10-minute budget fits anything.
    expect(run({ timeBudget: 10 })).toEqual(run({}));
  });

  it('format: listen leans to listening, do to doing', () => {
    expect(run({ format: 'listen' }).slice(0, 3).map(kindOf).sort()).toEqual(['breathing', 'meditation', 'sound']);
    expect(run({ format: 'do' }).slice(0, 3).map(kindOf).every((k) => ['tool', 'prompt', 'recovery'].includes(k))).toBe(true);
    expect(run({ format: 'mix' })).toEqual(run({}));
  });

  it('experience: someone practised gets tools first; someone new the basics', () => {
    expect(kindOf(run({ experience: 'practised' })[0])).toBe('tool');
    expect(['lesson', 'breathing']).toContain(kindOf(run({ experience: 'new' })[0]));
  });

  it('a practice started and not finished ranks down, at most twice over', () => {
    const list = run({ abandoned: { 'breathing:Short': 5 } });
    expect(list[list.length - 1]).toBe('breathing:Short');
  });

  it('support items are never ranked down for being abandoned', () => {
    const r = recommend(hand, { ...base, ...AWFUL, now: NIGHT.now, localTime: NIGHT.localTime, abandoned: { 'support:Lines': 2 } });
    expect(ids(r)).toContain('support:Lines');
  });

  it('a reorder-only term never makes an item relevant on its own', () => {
    // At night a focus meditation has no reason to be there; a sleep tool
    // is a starter. Leaning to listening mustn't put the meditation first.
    const night: ScoreCatalog = {
      items: [
        it_('meditation:Focus', 'meditation', 1, { needs: ['focus'] }),
        it_('tool:Sleep', 'tool', 2, { needs: ['sleep'] }),
      ],
      courses: [],
    };
    const s: Signals = { ...NIGHT, premium: true, format: 'listen', experience: 'practised' };
    expect(ids(recommend(night, s))[0]).toBe('tool:Sleep');
  });

  it('motivation is a need: a goal for it is a reason, and it starts mornings', () => {
    const c: ScoreCatalog = { items: [it_('tool:Small step', 'tool', 1, { needs: ['motivation'] })], courses: [] };
    expect(recommend(c, { ...MORNING, premium: true, goals: ['motivation'] }).items[0]).toMatchObject({
      reasonKey: 'goal',
      reasonArgs: { need: 'motivation' },
    });
    expect(ids(recommend(c, { ...MORNING, premium: true }))).toEqual(['tool:Small step']);
  });

  describe('holdout (personalise: false)', () => {
    it('ignores goals: no goal reasons, and nothing that waits for a shown need', () => {
      const r = recommend(real, { ...MORNING, premium: true, goals: ['urges', 'sleep'], limit: 20, personalise: false });
      expect(r.items.some((x) => x.reasonKey === 'goal')).toBe(false);
      const map = byId(real);
      expect(r.items.some((x) => map.get(x.id)!.kind === 'recovery')).toBe(false);
      expect(r).toEqual(recommend(real, { ...MORNING, premium: true, limit: 20 }));
    });

    it('ignores what helped, saves, habit, time, style, format and abandoned', () => {
      const personal: Partial<Signals> = {
        feelings: [{ id: 'meditation:Body scan', feeling: 1, at: '2026-11-01T10:00:00Z' }],
        saved: ['sound:Rainfall'],
        opensByKind: { sound: 9 },
        timeBudget: 2,
        experience: 'practised',
        format: 'do',
        abandoned: { 'breathing:Box breathing': 2 },
      };
      const s: Signals = { ...MORNING, premium: true, limit: 20 };
      expect(recommend(real, { ...s, ...personal, personalise: false })).toEqual(recommend(real, s));
    });

    it('keeps the safety rules', () => {
      const s: Signals = { ...NIGHT, ...AWFUL, premium: false, personalise: false, goals: ['good'] };
      const first = itemsOf(real, s)[0];
      expect(first.calmingSafe).toBe(true);
      expect(first.needs).toContain('panic');
      for (const item of itemsOf(real, s)) expect(isCalmingSafe(item), item.id).toBe(true);
    });

    it('keeps the course in progress', () => {
      const course = { id: 'anxiety7', day: 2 };
      const r = recommend(fixture, { ...MORNING, premium: true, course, personalise: false });
      expect(r.items[0]).toMatchObject({ reasonKey: 'course', reasonArgs: { course: 'anxiety7', day: 3 } });
    });
  });

  it('minutes come from the snapshot', () => {
    const c = parseSnapshot(
      { items: [{ id: 'a', kind: 'tool', minutes: 4 }, { id: 'b', kind: 'tool', minutes: 0 }, { id: 'c', kind: 'tool' }] },
      1,
      'x',
    );
    expect(c.items.get('a')!.minutes).toBe(4);
    expect(c.items.get('b')!.minutes).toBeNull();
    expect(c.items.get('c')!.minutes).toBeNull();
    expect(real.items.some((i) => typeof i.minutes === 'number')).toBe(true);
  });
});
