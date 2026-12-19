import * as path from 'path';
import { loadUniqueSites } from '../dailyChallenge';
import {
  COLLISION_WINDOW,
  COUNTRY_GAP_DAYS,
  SchedSite,
  addDays,
  difficultyTier,
  epochDay,
  hashSeed,
  levelOf,
  pickScheduledSite,
  rhythmFor,
  rotationOrder,
  seededShuffle,
  simulateSchedule,
  weekday,
} from '../heritageSchedule';

const SITES = loadUniqueSites(path.join(__dirname, '..', 'assets', 'whs_sites.json'));
const ORDER = rotationOrder(SITES);

describe('seeded shuffle', () => {
  it('is deterministic for a seed and a permutation of the input', () => {
    const a = seededShuffle(SITES, 'seed-a').map((s) => s.siteId);
    const b = seededShuffle(SITES, 'seed-a').map((s) => s.siteId);
    expect(a).toEqual(b);
    expect([...a].sort()).toEqual(SITES.map((s) => s.siteId).sort());
  });

  it('differs between seeds and from siteId order', () => {
    const a = seededShuffle(SITES, 'seed-a').map((s) => s.siteId);
    const c = seededShuffle(SITES, 'seed-b').map((s) => s.siteId);
    expect(a).not.toEqual(c);
    expect(ORDER.map((s) => s.siteId)).not.toEqual(SITES.map((s) => s.siteId));
  });

  it('does not depend on input order (pool is sorted first)', () => {
    const reversed = rotationOrder([...SITES].reverse()).map((s) => s.siteId);
    expect(reversed).toEqual(ORDER.map((s) => s.siteId));
  });

  it('hashSeed is stable', () => {
    expect(hashSeed('heritage-daily-v2')).toBe(hashSeed('heritage-daily-v2'));
    expect(hashSeed('a')).not.toBe(hashSeed('b'));
  });
});

describe('week rhythm', () => {
  // 2027-01-03 is a Sunday.
  const sun = '2027-01-03';
  it('maps weekdays to bands', () => {
    expect(weekday(sun)).toBe(0);
    expect(rhythmFor(sun)).toMatchObject({ label: 'showcase' });
    expect(rhythmFor(sun).bands[0]).toEqual([1]);
    expect(rhythmFor(addDays(sun, 1)).bands[0]).toEqual([1, 2]); // Mon
    expect(rhythmFor(addDays(sun, 2)).bands[0]).toEqual([1, 2]); // Tue
    expect(rhythmFor(addDays(sun, 3)).bands[0]).toEqual([3]); // Wed
    expect(rhythmFor(addDays(sun, 4)).bands[0]).toEqual([3]); // Thu
    expect(rhythmFor(addDays(sun, 5)).bands[0]).toEqual([4, 5]); // Fri
    expect(rhythmFor(addDays(sun, 6)).bands[0]).toEqual([4, 5]); // Sat
  });

  it('maps levels to the String tier released apps parse', () => {
    expect([1, 2, 3, 4, 5].map(difficultyTier)).toEqual(['easy', 'easy', 'medium', 'hard', 'hard']);
  });

  it('every site has a difficulty level 1–5 in the dataset', () => {
    for (const s of SITES) {
      expect(s.difficultyLevel).toBeGreaterThanOrEqual(1);
      expect(s.difficultyLevel).toBeLessThanOrEqual(5);
    }
    // Enough famous sites for a year of Sundays.
    expect(SITES.filter((s) => s.difficultyLevel === 1).length).toBeGreaterThan(60);
  });
});

describe('rotation over 365 simulated days', () => {
  const start = '2027-01-01';
  const days = simulateSchedule(ORDER, start, 365);

  it('never repeats a site', () => {
    const ids = days.map((d) => d.site.siteId);
    expect(new Set(ids).size).toBe(365);
  });

  it('no same country within 14 days', () => {
    for (let i = 0; i < days.length; i++) {
      for (let j = i + 1; j < Math.min(days.length, i + COUNTRY_GAP_DAYS); j++) {
        expect(`${days[j].date} ${days[j].site.countryCode}`).not.toBe(`${days[j].date} ${days[i].site.countryCode}`);
      }
    }
  });

  it('no same region on consecutive days', () => {
    for (let i = 1; i < days.length; i++) {
      expect(days[i].site.region).not.toBe(days[i - 1].site.region);
    }
  });

  it('follows the week rhythm on every day', () => {
    for (const d of days) {
      expect(rhythmFor(d.date).bands[0]).toContain(levelOf(d.site));
      expect(d.relaxed).toEqual([]);
    }
  });

  it('Sundays are famous showcase sites (level 1)', () => {
    const sundays = days.filter((d) => weekday(d.date) === 0);
    expect(sundays.length).toBe(52);
    for (const d of sundays) expect(levelOf(d.site)).toBe(1);
  });

  it('is deterministic', () => {
    const again = simulateSchedule(ORDER, start, 365).map((d) => d.site.siteId);
    expect(again).toEqual(days.map((d) => d.site.siteId));
  });
});

describe('pickScheduledSite', () => {
  it('keeps already published days unchanged and avoids their sites', () => {
    const published = new Map<string, SchedSite>([
      ['2027-01-01', SITES[0]],
      ['2027-01-02', SITES[1]],
    ]);
    const sim = simulateSchedule(ORDER, '2027-01-01', 30, published);
    expect(sim[0].site.siteId).toBe(SITES[0].siteId);
    expect(sim[1].site.siteId).toBe(SITES[1].siteId);
    const later = sim.slice(2).map((d) => d.site.siteId);
    expect(later).not.toContain(SITES[0].siteId);
    expect(later).not.toContain(SITES[1].siteId);
  });

  it('never repeats a site used within ±300 days (past or future)', () => {
    const date = '2027-06-01';
    const first = pickScheduledSite(ORDER, date, new Map()).site;
    const future = new Map<string, SchedSite>([[addDays(date, COLLISION_WINDOW), first]]);
    expect(pickScheduledSite(ORDER, date, future).site.siteId).not.toBe(first.siteId);
    const past = new Map<string, SchedSite>([[addDays(date, -COLLISION_WINDOW), first]]);
    expect(pickScheduledSite(ORDER, date, past).site.siteId).not.toBe(first.siteId);
    // Outside the window it is allowed again.
    const far = new Map<string, SchedSite>([[addDays(date, -COLLISION_WINDOW - 1), first]]);
    expect(pickScheduledSite(ORDER, date, far).site.siteId).toBe(first.siteId);
  });

  it('checks the next day too (out-of-order generation)', () => {
    const date = '2027-06-02'; // Wednesday
    const base = pickScheduledSite(ORDER, date, new Map()).site;
    const tomorrow = { siteId: 'x', countryCode: base.countryCode, region: base.region };
    const pick = pickScheduledSite(ORDER, date, new Map([[addDays(date, 1), tomorrow]])).site;
    expect(pick.region).not.toBe(base.region);
    expect(pick.countryCode).not.toBe(base.countryCode);
  });

  it('relaxes the difficulty band before breaking rotation rules', () => {
    const tiny: SchedSite[] = [
      { siteId: 'a', countryCode: 'AA', region: 'R1', difficultyLevel: 5 },
      { siteId: 'b', countryCode: 'BB', region: 'R2', difficultyLevel: 5 },
    ];
    const sunday = '2027-01-03';
    const res = pickScheduledSite(tiny, sunday, new Map([[addDays(sunday, -1), tiny[0]]]));
    expect(res.site.siteId).toBe('b');
    expect(res.relaxed.join(' ')).toContain('difficulty band');
  });

  it('reports pool exhaustion instead of throwing', () => {
    const tiny: SchedSite[] = [{ siteId: 'a', countryCode: 'AA', region: 'R1', difficultyLevel: 1 }];
    const res = pickScheduledSite(tiny, '2027-01-03', new Map([['2027-01-02', tiny[0]]]));
    expect(res.relaxed).toEqual(['pool exhausted']);
  });

  it('epochDay is UTC based', () => {
    expect(epochDay('1970-01-02')).toBe(1);
  });
});
