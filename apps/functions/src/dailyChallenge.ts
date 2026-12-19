import * as fs from 'fs';
import * as path from 'path';
import { getFirestore, Timestamp } from 'firebase-admin/firestore';
import { onSchedule } from 'firebase-functions/v2/scheduler';
import { onCall } from 'firebase-functions/v2/https';
import { GoogleGenAI } from '@google/genai';
import {
  ChallengeClue,
  ClueAudit,
  ClueGenerator,
  CheckedClues,
  KNOWN_CLUE_TYPES,
  MAX_CLUE_CHARS,
  MAX_HOOK_CHARS,
  buildFallbackClues,
  firstWordOf,
  forbiddenList,
  generateCheckedClues,
  toFlagEmoji,
} from './clueGuard';
import { countryName } from './countryData';
import {
  COLLISION_WINDOW,
  PickResult,
  RhythmLabel,
  SchedSite,
  addDays,
  difficultyTier,
  levelOf,
  pickScheduledSite,
  rhythmFor,
  rotationOrder,
} from './heritageSchedule';

// ── Types ─────────────────────────────────────────────────────────────────────

export interface WhsSite {
  siteId: string;
  name: string;
  countryCode: string;
  latitude: number;
  longitude: number;
  category: 'cultural' | 'natural' | 'mixed';
  region: string;
  inscriptionYear: number;
  shortDescription?: string;
  imageUrl?: string;
  criteria?: string[];
  /** 1 (famous) … 5 (obscure); built by tools/whs_difficulty (M376). */
  difficultyLevel?: number;
  /** Other names (e.g. the English Wikipedia title) for the clue guard rails. */
  aliases?: string[];
}

/**
 * Firestore `daily_challenge/{date}`.
 *
 * `difficulty` stays the String tier ('easy' | 'medium' | 'hard') that
 * released apps parse (`data['difficulty'] as String?`); the 1–5 level is in
 * `difficultyLevel`. All M376 fields are additive.
 */
export interface DailyChallengeDoc {
  siteId: string;
  clues: ChallengeClue[];
  generatedAt: Timestamp;
  difficulty: 'easy' | 'medium' | 'hard';
  difficultyLevel: number;
  rhythm: RhythmLabel;
  hook: string;
  clueAudit: ClueAudit;
  /** Region of the next day's site (teaser), or null if unknown. */
  nextRegion: string | null;
  /** Rotation rules relaxed to pick this site (empty = all held). */
  scheduleRelaxed: string[];
  scheduleVersion: 2;
}

// ── Dataset ───────────────────────────────────────────────────────────────────

/**
 * Loads the bundled whs_sites.json and deduplicates by siteId (transboundary
 * sites appear once per member country; we keep the first occurrence).
 */
export function loadUniqueSites(jsonPath = path.join(__dirname, 'assets', 'whs_sites.json')): WhsSite[] {
  const raw = fs.readFileSync(jsonPath, 'utf-8');
  const all: WhsSite[] = JSON.parse(raw);

  const seen = new Set<string>();
  const unique: WhsSite[] = [];
  for (const site of all) {
    if (!seen.has(site.siteId)) {
      seen.add(site.siteId);
      unique.push(site);
    }
  }
  unique.sort((a, b) => a.siteId.localeCompare(b.siteId));
  return unique;
}

// Loaded once at cold start.
const WHS_SITES = loadUniqueSites();
/** Seeded rotation order (H7). */
const ROTATION = rotationOrder(WHS_SITES);
const SITE_BY_ID = new Map(WHS_SITES.map((s) => [s.siteId, s]));

// ── Clue builders ─────────────────────────────────────────────────────────────

/**
 * Template clues used when AI generation fails or never passes the checks.
 * The country stays hidden until clue 4 (index 3).
 */
export function buildClues(site: WhsSite): ChallengeClue[] {
  return buildFallbackClues(site);
}

/** Gemini model used for clue writing. */
const GEMINI_MODEL = 'gemini-2.5-flash';

/** Builds the Gemini prompt; [feedback] lists problems from the last attempt. */
export function buildCluePrompt(site: WhsSite, feedback: string[] = []): string {
  const flag = toFlagEmoji(site.countryCode);
  const country = countryName(site.countryCode);
  const firstWord = firstWordOf(site.name);
  const descriptionLine = site.shortDescription ? `- Description: ${site.shortDescription}` : '';
  const criteriaLine = site.criteria?.length ? `- UNESCO criteria: (${site.criteria.join(')(')})` : '';
  const forbidden = forbiddenList(site).map((w) => `"${w}"`).join(', ');
  const types = KNOWN_CLUE_TYPES.filter((t) => t !== 'direct' && t !== 'location').join(', ');
  const feedbackBlock = feedback.length
    ? `\nYOUR PREVIOUS ATTEMPT WAS REJECTED BY AUTOMATIC CHECKS. Fix every problem:\n${feedback.map((f) => `  - ${f}`).join('\n')}\n`
    : '';

  return `You are writing clues for Roavvy — a daily mobile game where players guess a UNESCO World Heritage Site from 5 progressive clues. Roavvy is a daily retention game, not an expert geography quiz. Clues should be player-friendly, exciting, and useful. Every clue must add a new piece of information — never repeat the same fact in different wording.

TARGET DIFFICULTY (% of casual players who guess correctly after seeing only this clue):
  Clue 1 → ~30%  Broad geographic region + type of site + one distinctive physical feature. One brief sensory detail allowed.
  Clue 2 → ~50%  A memorable fact, famous characteristic, record-breaking feature, or well-known cultural/pop-culture association.
  Clue 3 → ~70%  Civilisation or culture + approximate historical era. Who built it, used it, worshipped there, or why it mattered.
  Clue 4 → ~90%  Reveal the country name plus useful local geography: nearest major city, river, mountain range, or coastline.
  Clue 5 → ~99%  Full reveal: country flag, country name, first word of site name.

HARD RULES (clues are machine-checked; breaking one rejects all clues):
  - Clues 1, 2 and 3 must NOT contain any of these words or names: ${forbidden}.
    That means no country name, no capital city, and no distinctive word from the site's name.
  - Every clue is at most ${MAX_CLUE_CHARS} characters. One or two short sentences.
  - Clue 4 may name the country but must not give the site name.
  - Clue 5 must be exactly: ${flag} ${country}. The site name starts with "${firstWord}".
  - "type" for clues 1–3 is one of: ${types}. Clue 4 type is "location" or "geography". Clue 5 type is "direct".
  - "hook": ONE memorable line (at most ${MAX_HOOK_CHARS} characters) that makes the site sound unforgettable, shown after the answer. It must not contain the site's name or any of the distinctive name words above.

QUALITY:
  - Avoid generic phrases like "ancient ruins" or "beautiful landscape" unless paired with a distinctive feature.
  - Prefer recognisable, famous characteristics over obscure academic facts.
  - Natural, exciting language suited to a daily mobile game.
${feedbackBlock}
SITE:
- Name: ${site.name}
- Country: ${country}
- Category: ${site.category}
- Inscription year: ${site.inscriptionYear}
- Region: ${site.region}
${descriptionLine}
${criteriaLine}

EXAMPLE (Colosseum, Rome — structure and difficulty curve only):
{"hook":"Fifty thousand Romans once roared here as gladiators fought below.","clues":[
  {"type":"geography","text":"Southern Europe. The largest amphitheatre ever built, ringed by tiered stone arches."},
  {"type":"pop_culture","text":"Russell Crowe fought for his life here in a 2000 epic; one of the most photographed buildings on Earth."},
  {"type":"historical","text":"Completed in 80 AD under Emperor Vespasian's dynasty and used for gladiator fights for four centuries."},
  {"type":"geography","text":"In Italy, in the centre of Rome — a short walk from the Forum and the Palatine Hill."},
  {"type":"direct","text":"🇮🇹 Italy. The site name starts with \\"Colosseum\\"."}
]}

Return ONLY valid JSON for the target site — no markdown, no explanation:
{"hook":"...","clues":[{"type":"...","text":"..."},{"type":"...","text":"..."},{"type":"...","text":"..."},{"type":"...","text":"..."},{"type":"direct","text":"${flag} ${country}. The site name starts with \\"${firstWord}\\"."}]}`;
}

/**
 * Vertex AI model candidates, tried in order. In Dec 2026 `gemini-2.5-flash`
 * in us-central1 returns 404 ("Publisher model … not found") for roavvy-dev,
 * so every day silently used template clues; `gemini-3-flash-preview` on the
 * `global` endpoint works. Override with GEMINI_MODEL / GEMINI_LOCATION.
 */
const GEMINI_CANDIDATES: { model: string; location: string }[] = [
  ...(process.env.GEMINI_MODEL
    ? [{ model: process.env.GEMINI_MODEL, location: process.env.GEMINI_LOCATION ?? 'global' }]
    : []),
  { model: 'gemini-3-flash-preview', location: 'global' },
  { model: GEMINI_MODEL, location: 'us-central1' },
];

/** Index of the first candidate that answered (sticky per instance). */
let workingCandidate = 0;

/** Gemini (Vertex AI) generator, or null if no client can be created. */
function geminiGenerator(): ClueGenerator | null {
  const projectId = process.env.GCLOUD_PROJECT ?? process.env.GCP_PROJECT ?? '';
  return async (prompt: string) => {
    let lastErr: unknown;
    for (let i = workingCandidate; i < GEMINI_CANDIDATES.length; i++) {
      const c = GEMINI_CANDIDATES[i];
      try {
        const ai = new GoogleGenAI({ vertexai: true, project: projectId, location: c.location });
        const response = await ai.models.generateContent({ model: c.model, contents: prompt });
        workingCandidate = i;
        return response.text ?? '';
      } catch (err) {
        lastErr = err;
        const msg = err instanceof Error ? err.message : String(err);
        // Only a missing model moves on to the next candidate.
        if (!/404|not found/i.test(msg)) throw err;
        console.warn(`[dailyChallenge] ${c.model}@${c.location} unavailable, trying next model`);
      }
    }
    throw lastErr ?? new Error('no Gemini model available');
  };
}

/**
 * Builds five checked clues + hook (M376): Gemini, regenerated up to twice
 * when a check fails, else the checked template fallback.
 */
export async function buildCheckedClues(site: WhsSite, generate: ClueGenerator | null): Promise<CheckedClues> {
  const result = await generateCheckedClues(site, (fb) => buildCluePrompt(site, fb), generate);
  console.log(
    `[dailyChallenge] clues for ${site.name} (${site.siteId}): source=${result.clueAudit.source} ` +
      `passed=${result.clueAudit.passed} attempts=${result.clueAudit.attempts}` +
      (result.clueAudit.reasons.length ? ` reasons=${JSON.stringify(result.clueAudit.reasons)}` : ''),
  );
  return result;
}

// ── Scheduling ────────────────────────────────────────────────────────────────

/** Returns the UTC date string for today in `YYYY-MM-DD` format. */
function todayUtc(): string {
  return new Date().toISOString().slice(0, 10);
}

type Db = ReturnType<typeof getFirestore>;

/** Days already scheduled in the ±COLLISION_WINDOW window (excluding [date]). */
async function loadScheduledWindow(db: Db, date: string): Promise<Map<string, SchedSite>> {
  const snap = await db
    .collection('daily_challenge')
    .where('__name__', '>=', addDays(date, -COLLISION_WINDOW))
    .where('__name__', '<=', addDays(date, COLLISION_WINDOW))
    .select('siteId')
    .get();
  const scheduled = new Map<string, SchedSite>();
  for (const d of snap.docs) {
    if (d.id === date) continue;
    const site = SITE_BY_ID.get(d.data().siteId as string);
    // Unknown ids (dataset changes) still block nothing but their own id.
    scheduled.set(d.id, site ?? { siteId: d.data().siteId as string, countryCode: '', region: '' });
  }
  return scheduled;
}

/** Pure: composes the Firestore document for a picked site. */
export function composeChallengeDoc(
  date: string,
  pick: PickResult<WhsSite>,
  checked: CheckedClues,
  nextRegion: string | null,
  now: Timestamp,
): DailyChallengeDoc {
  const level = levelOf(pick.site);
  return {
    siteId: pick.site.siteId,
    clues: checked.clues,
    generatedAt: now,
    difficulty: difficultyTier(level),
    difficultyLevel: level,
    rhythm: rhythmFor(date).label,
    hook: checked.hook,
    clueAudit: checked.clueAudit,
    nextRegion,
    scheduleRelaxed: pick.relaxed,
    scheduleVersion: 2,
  };
}

export interface WriteDeps {
  db?: Db;
  generate?: ClueGenerator | null;
  now?: () => Timestamp;
}

/**
 * Writes `daily_challenge/{date}` unless it already exists (published days
 * are never changed). Also keeps the previous day's `nextRegion` teaser in
 * sync when that day was written by this version.
 */
export async function writeDailyChallenge(
  date: string,
  deps: WriteDeps = {},
): Promise<{ siteId: string; alreadyExisted: boolean }> {
  const db = deps.db ?? getFirestore();
  const rotation = ROTATION;
  const ref = db.collection('daily_challenge').doc(date);

  const existing = await ref.get();
  if (existing.exists) {
    return { siteId: existing.data()!.siteId as string, alreadyExisted: true };
  }

  const scheduled = await loadScheduledWindow(db, date);
  const pick = pickScheduledSite(rotation, date, scheduled);
  const generate = deps.generate !== undefined ? deps.generate : geminiGenerator();
  const checked = await buildCheckedClues(pick.site, generate);

  // Teaser: tomorrow's region — the real one if scheduled, else the projected pick.
  const tomorrow = addDays(date, 1);
  let nextRegion: string | null = scheduled.get(tomorrow)?.region || null;
  if (!nextRegion) {
    const withToday = new Map(scheduled);
    withToday.set(date, pick.site);
    nextRegion = pickScheduledSite(rotation, tomorrow, withToday).site.region || null;
  }

  const doc = composeChallengeDoc(date, pick, checked, nextRegion, deps.now ? deps.now() : Timestamp.now());
  await ref.set(doc);

  // Keep yesterday's teaser true (only docs written by this version).
  const prevRef = db.collection('daily_challenge').doc(addDays(date, -1));
  const prev = await prevRef.get();
  if (prev.exists) {
    const p = prev.data()!;
    if (p.scheduleVersion === 2 && p.nextRegion !== pick.site.region) {
      await prevRef.update({ nextRegion: pick.site.region });
    }
  }

  return { siteId: pick.site.siteId, alreadyExisted: false };
}

// ── Exported Cloud Functions ──────────────────────────────────────────────────

/**
 * Runs on the 1st of each month at 00:05 UTC and pre-generates all challenge
 * documents for the following calendar month. Skips dates that already have
 * a document, so it is safe to re-run at any time.
 */
export const scheduleDailyChallenge = onSchedule(
  { schedule: '5 0 1 * *', timeZone: 'UTC', timeoutSeconds: 540 },
  async (_event) => {
    const now = new Date();
    const firstOfNextMonth = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 1, 1));
    const firstOfMonthAfter = new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + 2, 1));

    const dates: string[] = [];
    const cur = new Date(firstOfNextMonth);
    while (cur < firstOfMonthAfter) {
      dates.push(cur.toISOString().slice(0, 10));
      cur.setUTCDate(cur.getUTCDate() + 1);
    }

    let generated = 0;
    let skipped = 0;
    for (const date of dates) {
      const result = await writeDailyChallenge(date);
      if (result.alreadyExisted) {
        skipped++;
      } else {
        generated++;
        console.log(`[scheduleDailyChallenge] ${date} written: siteId=${result.siteId}`);
      }
    }
    console.log(`[scheduleDailyChallenge] Done — generated ${generated}, skipped ${skipped} existing.`);
  },
);

/**
 * onCall function for manual triggering and the app's prefetch.
 * Accepts an optional `date` string (YYYY-MM-DD); defaults to today UTC.
 * Returns the stored document (new or already existing).
 */
export const getDailyChallenge = onCall({ timeoutSeconds: 180 }, async (request) => {
  const date: string =
    typeof request.data?.date === 'string' && request.data.date.match(/^\d{4}-\d{2}-\d{2}$/)
      ? request.data.date
      : todayUtc();

  const result = await writeDailyChallenge(date);
  const doc = await getFirestore().collection('daily_challenge').doc(date).get();
  return { date, ...doc.data(), alreadyExisted: result.alreadyExisted };
});
