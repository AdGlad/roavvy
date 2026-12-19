import {
  GuardSite,
  MAX_REGENERATIONS,
  auditClues,
  buildFallbackClues,
  containsPhrase,
  forbiddenTerms,
  generateCheckedClues,
  normalizeClueType,
  parseModelOutput,
  siteNameTokens,
} from '../clueGuard';
import { COUNTRIES } from '../countryData';

const colosseum: GuardSite = {
  siteId: '91',
  name: 'Historic Centre of Rome, the Properties of the Holy See in that City Enjoying Extraterritorial Rights and San Paolo Fuori le Mura',
  countryCode: 'IT',
  category: 'cultural',
  region: 'Europe and North America',
  inscriptionYear: 1980,
  latitude: 41.89,
  aliases: ['Historic Centre of Rome'],
};

const angkor: GuardSite = {
  siteId: '668',
  name: 'Angkor',
  countryCode: 'KH',
  category: 'cultural',
  region: 'Asia and the Pacific',
  inscriptionYear: 1992,
  latitude: 13.43,
  aliases: ['Angkor Wat'],
};

const good = [
  { type: 'atmosphere', text: 'South-east Asia. A vast jungle temple city whose stone towers rise like lotus buds at dawn.' },
  { type: 'pop_culture', text: 'Lara Croft raided these roots-strangled temples on the big screen in 2001.' },
  { type: 'cultural', text: 'Built by the Khmer Empire between the 9th and 15th centuries as a Hindu, later Buddhist, capital.' },
  { type: 'geography', text: 'In Cambodia, just north of Siem Reap and the great Tonlé Sap lake.' },
  { type: 'direct', text: '🇰🇭 Cambodia. The site name starts with "Angkor".' },
];
const goodHook = 'The largest religious monument on Earth was built for a god-king.';

describe('siteNameTokens', () => {
  it('keeps distinctive words ≥ 4 letters and drops stopwords', () => {
    expect(siteNameTokens('Kaziranga National Park')).toEqual(['kaziranga']);
    expect(siteNameTokens('Great Barrier Reef')).toEqual(['barrier']);
    expect(siteNameTokens('Old Town of Ávila with its Extra-Muros Churches')).toEqual(['avila', 'extra', 'muros']);
  });
});

describe('containsPhrase', () => {
  it('matches whole words, case and accent insensitive', () => {
    expect(containsPhrase('Near the Tonlé Sap', 'tonle sap')).toBe(true);
    expect(containsPhrase('Italian food', 'Italy')).toBe(false);
    expect(containsPhrase('Roman Empire', 'Rome')).toBe(false);
    expect(containsPhrase('In ROME, Italy.', 'Rome')).toBe(true);
  });
});

describe('normalizeClueType', () => {
  it('maps cultural and unknown types into the known set', () => {
    expect(normalizeClueType('cultural', 0)).toBe('historical');
    expect(normalizeClueType('pop culture', 1)).toBe('pop_culture');
    expect(normalizeClueType('mystery', 0)).toBe('geography');
    expect(normalizeClueType('mystery', 3)).toBe('location');
    expect(normalizeClueType('atmosphere', 2)).toBe('atmosphere');
    expect(normalizeClueType('historical', 4)).toBe('direct');
  });
});

describe('auditClues', () => {
  it('passes clean clues and normalises types', () => {
    const r = auditClues(angkor, good, goodHook);
    expect(r.reasons).toEqual([]);
    expect(r.ok).toBe(true);
    expect(r.clues[2].type).toBe('historical');
  });

  it('rejects the country name in clues 1–3 (not in clue 4)', () => {
    const bad = good.map((c) => ({ ...c }));
    bad[1].text = 'Cambodia is proud of this one.';
    const r = auditClues(angkor, bad, goodHook);
    expect(r.ok).toBe(false);
    expect(r.reasons).toContain('clue 2 reveals country "Cambodia"');
    expect(r.reasons.some((x) => x.startsWith('clue 4'))).toBe(false);
  });

  it('rejects the capital', () => {
    const bad = good.map((c) => ({ ...c }));
    bad[0].text = 'A few hours from Phnom Penh.';
    expect(auditClues(angkor, bad, goodHook).reasons).toContain('clue 1 reveals capital "Phnom Penh"');
  });

  it('rejects site-name tokens and aliases', () => {
    const bad = good.map((c) => ({ ...c }));
    bad[2].text = 'Angkor Wat is the jewel here.';
    const reasons = auditClues(angkor, bad, goodHook).reasons;
    expect(reasons).toContain('clue 3 reveals alias "Angkor Wat"');
    expect(reasons).toContain('clue 3 reveals name token "angkor"');
  });

  it('rejects alternative country names', () => {
    const r = auditClues({ ...angkor, countryCode: 'GB' }, [
      { type: 'geography', text: 'A castle in Scotland.' },
      ...good.slice(1),
    ], goodHook);
    expect(r.reasons).toContain('clue 1 reveals country "Scotland"');
  });

  it('rejects clues over 140 characters and wrong counts', () => {
    const bad = good.map((c) => ({ ...c }));
    bad[3].text = 'x'.repeat(141);
    expect(auditClues(angkor, bad, goodHook).reasons).toContain('clue 4 too long (141 > 140)');
    expect(auditClues(angkor, good.slice(0, 4), goodHook).reasons).toContain('expected 5 clues, got 4');
  });

  it('checks the hook: present, ≤ 120 chars, no site name', () => {
    expect(auditClues(angkor, good, undefined).reasons).toContain('hook missing');
    expect(auditClues(angkor, good, 'y'.repeat(121)).reasons).toContain('hook too long (121 > 120)');
    expect(auditClues(angkor, good, 'Angkor is huge.').reasons).toContain('hook reveals name token "angkor"');
    // The hook may name the country.
    expect(auditClues(angkor, good, 'Cambodia’s pride.').ok).toBe(true);
  });
});

describe('checked fallback', () => {
  it('hides the country until clue 4', () => {
    const clues = buildFallbackClues(angkor);
    expect(clues).toHaveLength(5);
    for (const c of clues.slice(0, 3)) expect(containsPhrase(c.text, 'Cambodia')).toBe(false);
    expect(clues[3].type).toBe('location');
    expect(clues[3].text).toBe('🇰🇭 Found in Cambodia.');
    expect(clues[4].text).toBe('The site name begins with "Angkor".');
  });

  it('passes its own checks for every country in the table', () => {
    for (const code of Object.keys(COUNTRIES)) {
      const site = { ...angkor, countryCode: code, name: 'Test Site Zyx', aliases: [] };
      const r = auditClues(site, buildFallbackClues(site), 'A line.');
      expect(r.reasons).toEqual([]);
    }
  });

  it('swaps in a neutral clue when a template line would leak a name token', () => {
    const pacific: GuardSite = { ...angkor, name: 'Pacific Pearl', aliases: [] };
    const clues = buildFallbackClues(pacific);
    expect(forbiddenTerms(pacific).name).toContain('pacific');
    expect(clues[0].text).toBe('A Cultural World Heritage site.');
    expect(auditClues(pacific, clues, 'A line.').ok).toBe(true);
  });
});

describe('generateCheckedClues', () => {
  const asJson = (clues: unknown, hook = goodHook) => JSON.stringify({ hook, clues });

  it('publishes AI clues that pass on the first attempt', async () => {
    const gen = jest.fn().mockResolvedValue('```json\n' + asJson(good) + '\n```');
    const r = await generateCheckedClues(angkor, () => 'p', gen);
    expect(gen).toHaveBeenCalledTimes(1);
    expect(r.clueAudit).toEqual({ passed: true, attempts: 1, source: 'ai', reasons: [] });
    expect(r.hook).toBe(goodHook);
  });

  it('regenerates with feedback and records earlier reasons', async () => {
    const bad = good.map((c) => ({ ...c }));
    bad[0].text = 'Somewhere in Cambodia.';
    const prompts: string[][] = [];
    const gen = jest.fn().mockResolvedValueOnce(asJson(bad)).mockResolvedValueOnce(asJson(good));
    const r = await generateCheckedClues(angkor, (fb) => { prompts.push(fb); return 'p'; }, gen);
    expect(r.clueAudit.passed).toBe(true);
    expect(r.clueAudit.attempts).toBe(2);
    expect(r.clueAudit.source).toBe('ai');
    expect(r.clueAudit.reasons).toEqual(['a1: clue 1 reveals country "Cambodia"']);
    expect(prompts[1]).toEqual(['clue 1 reveals country "Cambodia"']);
  });

  it('falls back after 1 + 2 failed attempts; fallback hides the country until clue 4', async () => {
    const bad = good.map((c) => ({ ...c }));
    bad[2].text = 'Built near Phnom Penh.';
    const gen = jest.fn().mockResolvedValue(asJson(bad));
    const r = await generateCheckedClues(angkor, () => 'p', gen);
    expect(gen).toHaveBeenCalledTimes(1 + MAX_REGENERATIONS);
    expect(r.clueAudit.source).toBe('fallback');
    expect(r.clueAudit.passed).toBe(true);
    expect(r.clueAudit.attempts).toBe(3);
    expect(r.clueAudit.reasons).toHaveLength(3);
    expect(r.clues[3].text).toContain('Cambodia');
    expect(r.clues.slice(0, 3).some((c) => c.text.includes('Cambodia'))).toBe(false);
  });

  it('survives generator errors and malformed JSON', async () => {
    const gen = jest.fn().mockRejectedValueOnce(new Error('quota')).mockResolvedValue('not json');
    const r = await generateCheckedClues(angkor, () => 'p', gen);
    expect(r.clueAudit.source).toBe('fallback');
    expect(r.clueAudit.reasons[0]).toBe('a1: generation error: quota');
  });

  it('uses the fallback with 0 attempts when no generator is available', async () => {
    const r = await generateCheckedClues(colosseum, () => 'p', null);
    expect(r.clueAudit).toMatchObject({ passed: true, attempts: 0, source: 'fallback' });
  });

  it('parseModelOutput accepts an object or a bare array', () => {
    expect(parseModelOutput(asJson(good)).hook).toBe(goodHook);
    expect(parseModelOutput(JSON.stringify(good)).hook).toBeUndefined();
  });
});
