import { Timestamp } from 'firebase-admin/firestore';
import { buildClues, buildCluePrompt, loadUniqueSites, writeDailyChallenge } from '../dailyChallenge';
import { auditClues, buildFallbackHook } from '../clueGuard';
import { addDays, levelOf, rhythmFor, rotationOrder, simulateSchedule } from '../heritageSchedule';

const culturalNorth = {
  siteId: '86',
  name: 'Memphis and its Necropolis',
  countryCode: 'EG',
  latitude: 29.8575,
  longitude: 31.2225,
  category: 'cultural' as const,
  region: 'Africa and the Arab States',
  inscriptionYear: 1979,
};

const naturalSouth = {
  siteId: '999',
  name: 'Iguazu National Park',
  countryCode: 'AR',
  latitude: -25.686,
  longitude: -54.444,
  category: 'natural' as const,
  region: 'Latin America and the Caribbean',
  inscriptionYear: 1984,
};

const mixedRecent = {
  siteId: '500',
  name: 'Machu Picchu',
  countryCode: 'PE',
  latitude: -13.163,
  longitude: -72.545,
  category: 'mixed' as const,
  region: 'Latin America and the Caribbean',
  inscriptionYear: 2000, // post-1990 so category flavour applies
};

describe('buildClues', () => {
  describe('clue 1 — geography (category + region)', () => {
    it('uses "Cultural" for cultural sites', () => {
      const clue = buildClues(culturalNorth)[0];
      expect(clue.type).toBe('geography');
      expect(clue.text).toBe('A Cultural site in Africa and the Arab States.');
    });

    it('uses "Natural" for natural sites', () => {
      const clue = buildClues(naturalSouth)[0];
      expect(clue.type).toBe('geography');
      expect(clue.text).toBe('A Natural site in Latin America and the Caribbean.');
    });

    it('uses "Mixed Cultural and Natural" for mixed sites', () => {
      const clue = buildClues(mixedRecent)[0];
      expect(clue.type).toBe('geography');
      expect(clue.text).toBe(
        'A Mixed Cultural and Natural site in Latin America and the Caribbean.',
      );
    });
  });

  describe('clue 2 — historical (inscription year + hemisphere)', () => {
    it('Northern Hemisphere for positive latitude', () => {
      const clue = buildClues(culturalNorth)[1];
      expect(clue.type).toBe('historical');
      expect(clue.text).toBe('Inscribed in 1979. Located in the Northern Hemisphere.');
    });

    it('Southern Hemisphere for negative latitude', () => {
      const clue = buildClues(naturalSouth)[1];
      expect(clue.type).toBe('historical');
      expect(clue.text).toContain('Southern Hemisphere');
    });
  });

  describe('clue 4 — location (flag + country name, hidden until clue 4)', () => {
    it('includes the Egyptian flag and country name', () => {
      const clue = buildClues(culturalNorth)[3];
      expect(clue.type).toBe('location');
      expect(clue.text).toBe('🇪🇬 Found in Egypt.');
    });

    it('includes the Argentine flag and country name', () => {
      const clue = buildClues(naturalSouth)[3];
      expect(clue.type).toBe('location');
      expect(clue.text).toBe('🇦🇷 Found in Argentina.');
    });
  });

  describe('clue 3 — contextual hint', () => {
    it('marks very early sites (<=1980) as historical', () => {
      const clue = buildClues(culturalNorth)[2];
      expect(clue.type).toBe('historical');
      expect(clue.text).toContain('very first');
      expect(clue.text).toContain('1979');
    });

    it('marks early sites (1981–1990) as historical', () => {
      const clue = buildClues(naturalSouth)[2];
      expect(clue.type).toBe('historical');
      expect(clue.text).toContain('early years');
    });

    it('uses natural type for recent mixed sites', () => {
      const clue = buildClues(mixedRecent)[2];
      expect(clue.type).toBe('natural');
      expect(clue.text).toContain('both its cultural heritage and its natural landscape');
    });
  });

  describe('clue 5 — direct (first word of name)', () => {
    it('returns the first word of the site name', () => {
      const clue = buildClues(culturalNorth)[4];
      expect(clue.type).toBe('direct');
      expect(clue.text).toBe('The site name begins with "Memphis".');
    });

    it('returns the first word for single-word names', () => {
      const singleWord = { ...culturalNorth, name: 'Karnak' };
      const clue = buildClues(singleWord)[4];
      expect(clue.type).toBe('direct');
      expect(clue.text).toBe('The site name begins with "Karnak".');
    });
  });

  it('always returns an array of exactly 5 clues', () => {
    expect(buildClues(culturalNorth)).toHaveLength(5);
    expect(buildClues(naturalSouth)).toHaveLength(5);
    expect(buildClues(mixedRecent)).toHaveLength(5);
  });
});

// ── M376: writeDailyChallenge fields (fake Firestore) ───────────────────────

type DocData = Record<string, unknown>;

function fakeDb(initial: Record<string, DocData> = {}) {
  const store = new Map<string, DocData>(Object.entries(initial));
  const docRef = (id: string) => ({
    id,
    get: async () => ({ exists: store.has(id), id, data: () => store.get(id) }),
    set: async (d: DocData) => void store.set(id, d),
    update: async (d: DocData) => void store.set(id, { ...store.get(id), ...d }),
  });
  const query = (lo = '', hi = '￿'): Record<string, unknown> => ({
    where: (_f: string, op: string, v: string) => (op === '>=' ? query(v, hi) : query(lo, v)),
    select: () => query(lo, hi),
    get: async () => ({
      docs: [...store.keys()]
        .filter((k) => k >= lo && k <= hi)
        .map((k) => ({ id: k, data: () => store.get(k)! })),
    }),
  });
  const db = { collection: () => ({ doc: docRef, ...query() }) };
  return { db: db as never, store };
}

describe('writeDailyChallenge (M376 fields)', () => {
  const SITES = loadUniqueSites();
  const ORDER = rotationOrder(SITES);
  const byId = new Map(SITES.map((s) => [s.siteId, s]));
  const now = () => Timestamp.fromMillis(0);

  it('writes difficulty (String tier), level, hook, clueAudit, nextRegion', async () => {
    const { db, store } = fakeDb();
    const date = '2027-01-03'; // Sunday showcase
    const res = await writeDailyChallenge(date, { db, generate: null, now });
    const doc = store.get(date)!;
    const site = byId.get(res.siteId)!;
    expect(res.alreadyExisted).toBe(false);
    expect(levelOf(site)).toBe(1);
    expect(doc.difficulty).toBe('easy');
    expect(doc.difficultyLevel).toBe(1);
    expect(doc.rhythm).toBe('showcase');
    expect(typeof doc.hook).toBe('string');
    expect((doc.hook as string).length).toBeLessThanOrEqual(120);
    expect(doc.clueAudit).toMatchObject({ passed: true, attempts: 0, source: 'fallback' });
    expect(doc.clues).toHaveLength(5);
    expect(doc.scheduleVersion).toBe(2);
    // Projected teaser equals the region tomorrow actually gets.
    const projected = simulateSchedule(ORDER, date, 2)[1].site;
    expect(doc.nextRegion).toBe(projected.region);
    expect(doc.nextRegion).not.toBe(site.region);
  });

  it('never changes an already published day', async () => {
    const legacy = { siteId: '86', clues: [], generatedAt: now() };
    const { db, store } = fakeDb({ '2027-01-04': legacy });
    const res = await writeDailyChallenge('2027-01-04', { db, generate: null, now });
    expect(res).toEqual({ siteId: '86', alreadyExisted: true });
    expect(store.get('2027-01-04')).toBe(legacy);
  });

  it('keeps yesterday’s teaser in sync, but leaves legacy docs alone', async () => {
    const { db, store } = fakeDb();
    await writeDailyChallenge('2027-01-05', { db, generate: null, now });
    store.set('2027-01-05', { ...store.get('2027-01-05')!, nextRegion: 'Stale' });
    await writeDailyChallenge('2027-01-06', { db, generate: null, now });
    const tomorrowSite = byId.get(store.get('2027-01-06')!.siteId as string)!;
    expect(store.get('2027-01-05')!.nextRegion).toBe(tomorrowSite.region);

    const legacy = { siteId: '86', clues: [], generatedAt: now() };
    const { db: db2, store: s2 } = fakeDb({ '2027-02-01': legacy });
    await writeDailyChallenge('2027-02-02', { db: db2, generate: null, now });
    expect(s2.get('2027-02-01')).toBe(legacy);
  });

  it('a generated week follows the rhythm and the rotation rules', async () => {
    const { db, store } = fakeDb();
    const start = '2027-03-01'; // Monday
    for (let i = 0; i < 7; i++) await writeDailyChallenge(addDays(start, i), { db, generate: null, now });
    let prevRegion = '';
    const countries = new Set<string>();
    for (let i = 0; i < 7; i++) {
      const date = addDays(start, i);
      const site = byId.get(store.get(date)!.siteId as string)!;
      expect(rhythmFor(date).bands[0]).toContain(levelOf(site));
      expect(site.region).not.toBe(prevRegion);
      expect(countries.has(site.countryCode)).toBe(false);
      prevRegion = site.region;
      countries.add(site.countryCode);
    }
  });
});

describe('checked fallback over the real dataset', () => {
  it('passes the guard rails for every site and hides the country until clue 4', () => {
    for (const site of loadUniqueSites()) {
      const clues = buildClues(site);
      const r = auditClues(site, clues, buildFallbackHook(site));
      expect(`${site.siteId}: ${r.reasons.join('; ')}`).toBe(`${site.siteId}: `);
      expect(clues[3].type).toBe('location');
    }
  });
});

describe('buildCluePrompt', () => {
  it('lists forbidden words, the hook rule and regeneration feedback', () => {
    const p = buildCluePrompt(
      { ...culturalNorth, longitude: 31.2, aliases: ['Pyramids of Giza'] },
      ['clue 1 reveals country "Egypt"'],
    );
    expect(p).toContain('"Egypt"');
    expect(p).toContain('"Cairo"');
    expect(p).toContain('"memphis"');
    expect(p).toContain('"Pyramids of Giza"');
    expect(p).toContain('"hook"');
    expect(p).toContain('clue 1 reveals country "Egypt"');
    expect(p).not.toContain('cultural, natural');
  });
});
