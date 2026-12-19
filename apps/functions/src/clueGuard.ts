/**
 * Clue guard rails for Heritage Daily (M376, ADR-200).
 *
 * Generated clues are checked before they are published:
 *   - exactly 5 clues, each non-empty and ≤ 140 characters;
 *   - clues 1–3 contain no country name (or common alternative), no capital,
 *     no distinctive site-name token (≥ 4 letters, minus stopwords) and no
 *     alias of the site;
 *   - clue types are mapped into the set the app knows (`cultural` and any
 *     unknown type are mapped, not rejected);
 *   - the hook (one memorable line) is ≤ 120 characters and does not contain
 *     the site name, its tokens or aliases.
 *
 * Pure functions; the Gemini call is injected so tests can fake it.
 */

import { capitalTerms, countryName, countryTerms } from './countryData';

export type ClueType =
  | 'geography'
  | 'historical'
  | 'location'
  | 'natural'
  | 'direct'
  | 'atmosphere'
  | 'pop_culture';

/** Types the app styles (daily_challenge_screen.dart `_typeStyle`). */
export const KNOWN_CLUE_TYPES: readonly ClueType[] = [
  'geography',
  'historical',
  'location',
  'natural',
  'direct',
  'atmosphere',
  'pop_culture',
];

export interface ChallengeClue {
  type: ClueType;
  text: string;
}

export interface GuardSite {
  siteId: string;
  name: string;
  countryCode: string;
  category: 'cultural' | 'natural' | 'mixed';
  region: string;
  inscriptionYear: number;
  latitude: number;
  aliases?: string[];
}

export interface ClueAudit {
  passed: boolean;
  /** Generation attempts made (AI attempts; 0 when AI was unavailable). */
  attempts: number;
  /** `ai` = published Gemini clues; `fallback` = checked template clues. */
  source: 'ai' | 'fallback';
  /** Problems found, prefixed with the attempt ("a1: …"); empty when clean first time. */
  reasons: string[];
}

export const MAX_CLUE_CHARS = 140;
export const MAX_HOOK_CHARS = 120;
/** Regenerations after the first attempt. */
export const MAX_REGENERATIONS = 2;

// ── Type mapping ─────────────────────────────────────────────────────────────

const TYPE_ALIASES: Record<string, ClueType> = {
  cultural: 'historical',
  culture: 'historical',
  history: 'historical',
  category: 'geography',
  region: 'geography',
  nature: 'natural',
  'pop culture': 'pop_culture',
  popculture: 'pop_culture',
  'pop-culture': 'pop_culture',
  sensory: 'atmosphere',
  country: 'location',
};

/** Maps any clue type into the app's known set. */
export function normalizeClueType(raw: unknown, index: number): ClueType {
  if (index === 4) return 'direct';
  const t = String(raw ?? '').trim().toLowerCase();
  if ((KNOWN_CLUE_TYPES as readonly string[]).includes(t)) return t as ClueType;
  if (TYPE_ALIASES[t]) return TYPE_ALIASES[t];
  return index === 3 ? 'location' : 'geography';
}

// ── Forbidden terms ──────────────────────────────────────────────────────────

/**
 * Generic words that appear in many site names and say nothing about which
 * site it is. Tokens in this list may appear in clues.
 */
export const NAME_STOPWORDS = new Set<string>([
  // grammar
  'with', 'from', 'into', 'their', 'there', 'that', 'this', 'these', 'those', 'which', 'other', 'along', 'around', 'between', 'over', 'under', 'within', 'near', 'part', 'parts', 'including', 'associated', 'related',
  // directions / size
  'north', 'south', 'east', 'west', 'northern', 'southern', 'eastern', 'western', 'central', 'upper', 'lower', 'great', 'greater', 'little', 'high', 'new', 'early', 'late', 'first', 'main', 'grand', 'royal', 'holy', 'sacred', 'saint',
  // heritage boilerplate
  'site', 'sites', 'historic', 'historical', 'centre', 'center', 'city', 'cities', 'town', 'towns', 'village', 'villages', 'ancient', 'archaeological', 'cultural', 'natural', 'landscape', 'landscapes', 'area', 'areas', 'complex', 'complexes', 'monument', 'monuments', 'buildings', 'building', 'ensemble', 'reserve', 'reserves', 'property', 'region', 'regions', 'protected', 'heritage', 'world', 'group', 'remains', 'national', 'park', 'parks', 'route', 'routes', 'trail', 'district', 'quarter', 'zone', 'works', 'settlement', 'settlements', 'architecture', 'architectural', 'traditional', 'property', 'properties', 'historical', 'medieval', 'prehistoric', 'colonial', 'cultures', 'system', 'systems', 'network', 'collection', 'serial', 'transboundary', 'extension',
  // building / landform types
  'church', 'churches', 'temple', 'temples', 'castle', 'castles', 'cathedral', 'palace', 'palaces', 'fortress', 'fortresses', 'fort', 'forts', 'fortifications', 'mosque', 'mosques', 'monastery', 'monasteries', 'abbey', 'convent', 'tomb', 'tombs', 'cave', 'caves', 'valley', 'valleys', 'island', 'islands', 'mountain', 'mountains', 'lake', 'lakes', 'river', 'rivers', 'coast', 'coastal', 'desert', 'forest', 'forests', 'wildlife', 'sanctuary', 'port', 'harbour', 'harbor', 'mines', 'mining', 'industrial', 'bridge', 'canal', 'canals', 'garden', 'gardens', 'villa', 'villas', 'rock', 'rocks', 'art', 'paintings', 'shrine', 'shrines', 'walls', 'wall', 'gate', 'square', 'old', 'house', 'houses', 'mission', 'missions', 'pilgrimage', 'religious', 'burial', 'mounds', 'necropolis', 'ruins', 'marine', 'bay', 'falls', 'waterfall', 'volcano', 'volcanoes', 'volcanic', 'glacier', 'glaciers', 'reef', 'reefs', 'wetland', 'wetlands', 'delta', 'plateau', 'hills', 'hill', 'peninsula', 'steppe', 'savanna', 'rainforest', 'rainforests', 'tropical', 'conservation', 'ecosystem', 'ecosystems', 'biosphere', 'fossil', 'fossils',
]);

/** Lower-case, strip accents, keep letters/digits/apostrophes as word chars. */
export function fold(s: string): string {
  return s
    .normalize('NFD')
    .replace(/[̀-ͯ]/g, '')
    .replace(/[’`]/g, "'")
    .toLowerCase();
}

/** Distinctive tokens of a site name: ≥ 4 letters, not a stopword. */
export function siteNameTokens(name: string): string[] {
  const words = fold(name).split(/[^a-z0-9']+/).map((w) => w.replace(/^'+|'+$/g, '').replace(/'s$/, ''));
  const out = new Set<string>();
  for (const w of words) {
    if (w.length >= 4 && !NAME_STOPWORDS.has(w) && !/^\d+$/.test(w)) out.add(w);
  }
  return [...out];
}

function escapeRe(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/** True when [phrase] appears in [text] as whole words (case/accent-insensitive). */
export function containsPhrase(text: string, phrase: string): boolean {
  const p = fold(phrase).trim();
  if (!p) return false;
  const re = new RegExp(`(^|[^a-z0-9])${escapeRe(p)}($|[^a-z0-9])`);
  return re.test(fold(text));
}

export interface ForbiddenTerms {
  country: string[];
  capital: string[];
  name: string[];
  alias: string[];
}

export function forbiddenTerms(site: GuardSite): ForbiddenTerms {
  const aliases = (site.aliases ?? []).filter((a) => a.trim().length > 0);
  const aliasTokens = aliases.flatMap(siteNameTokens);
  return {
    country: countryTerms(site.countryCode),
    capital: capitalTerms(site.countryCode),
    name: [...new Set([...siteNameTokens(site.name), ...aliasTokens])],
    alias: aliases,
  };
}

/** Every forbidden word as one flat list (for the Gemini prompt). */
export function forbiddenList(site: GuardSite): string[] {
  const t = forbiddenTerms(site);
  return [...new Set([...t.country, ...t.capital, ...t.alias, ...t.name])];
}

/** Problems that make [text] reveal the answer (empty = clean). */
export function revealProblems(text: string, terms: ForbiddenTerms, opts: { country: boolean }): string[] {
  const out: string[] = [];
  if (opts.country) {
    for (const c of terms.country) if (containsPhrase(text, c)) out.push(`country "${c}"`);
    for (const c of terms.capital) if (containsPhrase(text, c)) out.push(`capital "${c}"`);
  }
  for (const a of terms.alias) if (containsPhrase(text, a)) out.push(`alias "${a}"`);
  for (const t of terms.name) if (containsPhrase(text, t)) out.push(`name token "${t}"`);
  return out;
}

// ── Audit ────────────────────────────────────────────────────────────────────

export interface AuditResult {
  ok: boolean;
  reasons: string[];
  clues: ChallengeClue[];
  hook?: string;
}

/**
 * Checks raw generated output. Types are normalised (not a failure); every
 * other problem is a reason. Returns the normalised clues.
 */
export function auditClues(site: GuardSite, raw: unknown, rawHook?: unknown): AuditResult {
  const reasons: string[] = [];
  const terms = forbiddenTerms(site);
  const list = Array.isArray(raw) ? raw : [];
  if (list.length !== 5) reasons.push(`expected 5 clues, got ${list.length}`);

  const clues: ChallengeClue[] = list.slice(0, 5).map((c, i) => {
    const obj = (c && typeof c === 'object' ? c : { text: c }) as { type?: unknown; text?: unknown };
    return { type: normalizeClueType(obj.type, i), text: String(obj.text ?? '').trim() };
  });

  clues.forEach((c, i) => {
    const n = i + 1;
    if (!c.text) reasons.push(`clue ${n} empty`);
    if (c.text.length > MAX_CLUE_CHARS) reasons.push(`clue ${n} too long (${c.text.length} > ${MAX_CLUE_CHARS})`);
    if (i < 3) {
      for (const p of revealProblems(c.text, terms, { country: true })) reasons.push(`clue ${n} reveals ${p}`);
    }
  });

  let hook: string | undefined;
  if (typeof rawHook === 'string' && rawHook.trim()) {
    hook = rawHook.trim();
    if (hook.length > MAX_HOOK_CHARS) reasons.push(`hook too long (${hook.length} > ${MAX_HOOK_CHARS})`);
    for (const p of revealProblems(hook, terms, { country: false })) reasons.push(`hook reveals ${p}`);
  } else {
    reasons.push('hook missing');
  }

  return { ok: reasons.length === 0, reasons, clues, hook };
}

// ── Checked fallback ─────────────────────────────────────────────────────────

/** Converts a 2-letter ISO country code to a flag emoji. */
export function toFlagEmoji(countryCode: string): string {
  const code = countryCode.toUpperCase();
  if (!/^[A-Z]{2}$/.test(code)) return '';
  return (
    String.fromCodePoint(0x1f1e6 + (code.charCodeAt(0) - 65)) +
    String.fromCodePoint(0x1f1e6 + (code.charCodeAt(1) - 65))
  );
}

export function firstWordOf(name: string): string {
  return name.split(/[\s,()–-]/)[0];
}

/**
 * Template clues that keep the country hidden until clue 4:
 *   1 geography  — category + UNESCO region
 *   2 historical — inscription year + hemisphere
 *   3 historical|natural — age milestone or category flavour
 *   4 location   — flag + country name
 *   5 direct     — first word of the site name
 */
export function buildFallbackClues(site: GuardSite): ChallengeClue[] {
  const categoryLabel =
    site.category === 'cultural' ? 'Cultural' : site.category === 'natural' ? 'Natural' : 'Mixed Cultural and Natural';
  const hemisphere = site.latitude >= 0 ? 'Northern Hemisphere' : 'Southern Hemisphere';
  const flag = toFlagEmoji(site.countryCode);

  let flavourType: ClueType;
  let flavour: string;
  if (site.inscriptionYear <= 1980) {
    flavourType = 'historical';
    flavour = `One of the very first sites ever inscribed on the UNESCO World Heritage List (${site.inscriptionYear}).`;
  } else if (site.inscriptionYear <= 1990) {
    flavourType = 'historical';
    flavour = `Inscribed in the early years of the UNESCO World Heritage List (${site.inscriptionYear}).`;
  } else if (site.category === 'natural') {
    flavourType = 'natural';
    flavour = 'A place of exceptional natural beauty or ecological importance.';
  } else if (site.category === 'mixed') {
    flavourType = 'natural';
    flavour = 'A site recognised for both its cultural heritage and its natural landscape.';
  } else {
    flavourType = 'historical';
    flavour = 'A place of outstanding historical, artistic, or archaeological significance.';
  }

  const clues: ChallengeClue[] = [
    { type: 'geography', text: `A ${categoryLabel} site in ${site.region}.` },
    { type: 'historical', text: `Inscribed in ${site.inscriptionYear}. Located in the ${hemisphere}.` },
    { type: flavourType, text: flavour },
    { type: 'location', text: `${flag} Found in ${countryName(site.countryCode)}.`.trim() },
    { type: 'direct', text: `The site name begins with "${firstWordOf(site.name)}".` },
  ];

  // Belt and braces: if a template clue 1–3 still trips a check (e.g. a site
  // name token that is also in the region name), swap in a neutral line.
  const terms = forbiddenTerms(site);
  for (let i = 0; i < 3; i++) {
    if (revealProblems(clues[i].text, terms, { country: true }).length > 0) {
      clues[i] = i === 0
        ? { type: 'geography', text: `A ${categoryLabel} World Heritage site.` }
        : { type: 'historical', text: `On the UNESCO World Heritage List since ${site.inscriptionYear}.` };
    }
  }
  return clues;
}

export function buildFallbackHook(site: GuardSite): string {
  const kind = site.category === 'natural' ? 'natural wonder' : site.category === 'mixed' ? 'natural and cultural treasure' : 'cultural treasure';
  return `A ${kind} on the World Heritage List since ${site.inscriptionYear}.`;
}

// ── Checked generation ───────────────────────────────────────────────────────

/** Calls the model with a prompt and returns its raw text. */
export type ClueGenerator = (prompt: string) => Promise<string>;

export interface CheckedClues {
  clues: ChallengeClue[];
  hook: string;
  clueAudit: ClueAudit;
}

/** Parses model output: `{hook, clues}` object, or a bare clue array. */
export function parseModelOutput(text: string): { clues: unknown; hook?: unknown } {
  const cleaned = text.replace(/^```(?:json)?\s*/m, '').replace(/\s*```\s*$/m, '').trim();
  const parsed = JSON.parse(cleaned) as unknown;
  if (Array.isArray(parsed)) return { clues: parsed };
  if (parsed && typeof parsed === 'object') {
    const o = parsed as { clues?: unknown; hook?: unknown };
    return { clues: o.clues, hook: o.hook };
  }
  throw new Error('model output is not JSON object/array');
}

/**
 * Generates clues with [generate], checks them, regenerates up to
 * MAX_REGENERATIONS times (feeding back the reasons), else returns the
 * checked fallback. Never throws.
 */
export async function generateCheckedClues(
  site: GuardSite,
  buildPrompt: (feedback: string[]) => string,
  generate: ClueGenerator | null,
): Promise<CheckedClues> {
  const reasons: string[] = [];
  let attempts = 0;
  if (generate) {
    let feedback: string[] = [];
    for (let a = 1; a <= 1 + MAX_REGENERATIONS; a++) {
      attempts = a;
      try {
        const out = parseModelOutput(await generate(buildPrompt(feedback)));
        const res = auditClues(site, out.clues, out.hook);
        if (res.ok) {
          return {
            clues: res.clues,
            hook: res.hook!,
            clueAudit: { passed: true, attempts: a, source: 'ai', reasons },
          };
        }
        reasons.push(...res.reasons.map((r) => `a${a}: ${r}`));
        feedback = res.reasons;
      } catch (err) {
        const msg = err instanceof Error ? err.message : String(err);
        reasons.push(`a${a}: generation error: ${msg.slice(0, 120)}`);
        feedback = [];
      }
    }
  }

  const clues = buildFallbackClues(site);
  const hook = buildFallbackHook(site);
  const check = auditClues(site, clues, hook);
  reasons.push(...check.reasons.map((r) => `fallback: ${r}`));
  return {
    clues: check.clues,
    hook,
    clueAudit: { passed: check.ok, attempts, source: 'fallback', reasons },
  };
}
