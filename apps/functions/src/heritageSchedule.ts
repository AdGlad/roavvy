/**
 * Heritage Daily site rotation and week rhythm (M371 H7 + M376, ADR-200).
 *
 * Pure functions — no Firestore, no network — so the whole schedule can be
 * simulated in unit tests and by the admin preview script.
 *
 * Rotation:
 *   - The unique site pool is put through a seeded Fisher–Yates shuffle
 *     (deterministic for a given seed and dataset).
 *   - Each date starts at cursor `epochDay % N` in that order and walks
 *     forward to the first site that passes every rule:
 *       1. not used in the ±COLLISION_WINDOW-day window (never repeats there);
 *       2. no same country within 14 days (either side);
 *       3. not the same region as the previous or next scheduled day;
 *       4. difficulty level in the day's rhythm band.
 *   - If nothing passes, the difficulty band widens step by step, then the
 *     region rule and the country rule are dropped (in that order). Rule 1 is
 *     never dropped unless the whole pool is used. Every relaxation is
 *     reported so the admin script can show it.
 *
 * Week rhythm (UTC weekday of the challenge date):
 *   Mon/Tue easier (1–2) · Wed/Thu medium (3) · Fri/Sat harder (4–5) ·
 *   Sun showcase (1, the famous sites).
 */

export interface SchedSite {
  siteId: string;
  countryCode: string;
  region: string;
  /** 1 (famous/easy) … 5 (obscure/hard). Missing → treated as 3. */
  difficultyLevel?: number;
}

/** Seed for the production rotation. Changing it reshuffles future days. */
export const SCHEDULE_SEED = 'heritage-daily-v2';

/** Days on each side of a date that must not repeat a site. */
export const COLLISION_WINDOW = 300;

/** A country may not reappear until this many days have passed. */
export const COUNTRY_GAP_DAYS = 14;

// ── Seeded shuffle ───────────────────────────────────────────────────────────

/** FNV-1a 32-bit hash of a string. */
export function hashSeed(seed: string): number {
  let h = 0x811c9dc5;
  for (let i = 0; i < seed.length; i++) {
    h ^= seed.charCodeAt(i);
    h = Math.imul(h, 0x01000193);
  }
  return h >>> 0;
}

/** mulberry32 PRNG → floats in [0, 1). */
export function mulberry32(seed: number): () => number {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * Returns a new array with [items] shuffled deterministically by [seed].
 * Input order matters, so callers sort the pool (by siteId) first.
 */
export function seededShuffle<T>(items: readonly T[], seed: string): T[] {
  const out = items.slice();
  const rand = mulberry32(hashSeed(seed));
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(rand() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** The pool in rotation order: sorted by siteId, then seeded-shuffled. */
export function rotationOrder<T extends SchedSite>(sites: readonly T[], seed = SCHEDULE_SEED): T[] {
  const sorted = sites.slice().sort((a, b) => a.siteId.localeCompare(b.siteId));
  return seededShuffle(sorted, seed);
}

// ── Dates ────────────────────────────────────────────────────────────────────

export function epochDay(date: string): number {
  return Math.floor(Date.parse(date + 'T00:00:00Z') / 86_400_000);
}

export function addDays(date: string, n: number): string {
  const d = new Date(date + 'T00:00:00Z');
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
}

/** 0 = Sunday … 6 = Saturday. */
export function weekday(date: string): number {
  return new Date(date + 'T00:00:00Z').getUTCDay();
}

// ── Week rhythm ──────────────────────────────────────────────────────────────

export type RhythmLabel = 'showcase' | 'easy' | 'medium' | 'hard';

export interface Rhythm {
  label: RhythmLabel;
  /** Acceptable difficulty levels, tightest first; later entries are relaxations. */
  bands: number[][];
}

export function rhythmFor(date: string): Rhythm {
  switch (weekday(date)) {
    case 0:
      return { label: 'showcase', bands: [[1], [1, 2], [1, 2, 3], [1, 2, 3, 4, 5]] };
    case 1:
    case 2:
      return { label: 'easy', bands: [[1, 2], [1, 2, 3], [1, 2, 3, 4, 5]] };
    case 3:
    case 4:
      return { label: 'medium', bands: [[3], [2, 3, 4], [1, 2, 3, 4, 5]] };
    default:
      return { label: 'hard', bands: [[4, 5], [3, 4, 5], [1, 2, 3, 4, 5]] };
  }
}

/** Released apps read `difficulty` as a String tier; keep that contract. */
export function difficultyTier(level: number): 'easy' | 'medium' | 'hard' {
  if (level <= 2) return 'easy';
  if (level === 3) return 'medium';
  return 'hard';
}

export function levelOf(site: SchedSite): number {
  const l = site.difficultyLevel;
  return typeof l === 'number' && l >= 1 && l <= 5 ? l : 3;
}

// ── Picker ───────────────────────────────────────────────────────────────────

export interface PickResult<T extends SchedSite> {
  site: T;
  /** Rules relaxed to find a site (empty = every rule held). */
  relaxed: string[];
}

/**
 * Picks the site for [date].
 *
 * @param order      pool in rotation order (see [rotationOrder]).
 * @param scheduled  already scheduled days near [date] (date → site), past
 *                   and future, at least ±COLLISION_WINDOW days. [date]
 *                   itself must not be in it.
 */
export function pickScheduledSite<T extends SchedSite>(
  order: readonly T[],
  date: string,
  scheduled: ReadonlyMap<string, SchedSite>,
): PickResult<T> {
  const n = order.length;
  if (n === 0) throw new Error('empty site pool');

  const used = new Set<string>();
  const recentCountries = new Set<string>();
  const neighbourRegions = new Set<string>();
  for (const [d, s] of scheduled) {
    if (d === date) continue;
    const gap = Math.abs(epochDay(d) - epochDay(date));
    if (gap <= COLLISION_WINDOW) used.add(s.siteId);
    if (gap < COUNTRY_GAP_DAYS) recentCountries.add(s.countryCode);
    if (gap === 1) neighbourRegions.add(s.region);
  }

  const start = ((epochDay(date) % n) + n) % n;
  const rhythm = rhythmFor(date);
  const fullBand = [1, 2, 3, 4, 5];

  const stages: { band: number[]; region: boolean; country: boolean; relaxed: string[] }[] = [];
  rhythm.bands.forEach((band, i) => {
    stages.push({ band, region: true, country: true, relaxed: i === 0 ? [] : [`difficulty band → ${band.join(',')}`] });
  });
  stages.push({ band: fullBand, region: false, country: true, relaxed: ['difficulty', 'region'] });
  stages.push({ band: fullBand, region: false, country: false, relaxed: ['difficulty', 'region', 'country'] });

  for (const stage of stages) {
    for (let k = 0; k < n; k++) {
      const c = order[(start + k) % n];
      if (used.has(c.siteId)) continue;
      if (!stage.band.includes(levelOf(c))) continue;
      if (stage.region && neighbourRegions.has(c.region)) continue;
      if (stage.country && recentCountries.has(c.countryCode)) continue;
      return { site: c, relaxed: stage.relaxed };
    }
  }
  return { site: order[start], relaxed: ['pool exhausted'] };
}

/**
 * Simulates [days] consecutive days from [startDate] (each day sees the ones
 * before it). Used by tests and the admin preview.
 */
export function simulateSchedule<T extends SchedSite>(
  order: readonly T[],
  startDate: string,
  days: number,
  existing: ReadonlyMap<string, SchedSite> = new Map(),
): { date: string; site: T; relaxed: string[] }[] {
  const scheduled = new Map<string, SchedSite>(existing);
  const out: { date: string; site: T; relaxed: string[] }[] = [];
  for (let i = 0; i < days; i++) {
    const date = addDays(startDate, i);
    const known = scheduled.get(date);
    if (known) {
      const site = order.find((s) => s.siteId === known.siteId);
      if (site) out.push({ date, site, relaxed: [] });
      continue;
    }
    const pick = pickScheduledSite(order, date, scheduled);
    scheduled.set(date, pick.site);
    out.push({ date, ...pick });
  }
  return out;
}
