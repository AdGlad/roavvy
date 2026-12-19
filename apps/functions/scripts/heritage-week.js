#!/usr/bin/env node
/**
 * heritage-week.js — READ-ONLY review of the next Heritage Daily days (M376).
 *
 * Lists the next N days (default 7) with site, difficulty, rhythm, region and,
 * for days already generated, the clue audit + hook + clues. Days not yet
 * generated show the PROJECTED pick (same picker as the Cloud Function, using
 * the days already in Firestore). Never writes anything.
 *
 * Usage (from apps/functions, after `npm run build`):
 *   node scripts/heritage-week.js --project roavvy-dev [--from YYYY-MM-DD] [--days 7] [--clues]
 *
 * --project is REQUIRED (no default — the repo's default Firebase project is
 * prod). Auth: `gcloud auth application-default login`.
 */

'use strict';

const fs = require('fs');
const path = require('path');

const args = process.argv.slice(2);
function arg(flag, def) {
  const i = args.indexOf(flag);
  return i === -1 || i + 1 >= args.length ? def : args[i + 1];
}

const projectId = arg('--project', null);
if (!projectId) {
  console.error('Missing --project (e.g. --project roavvy-dev). Refusing to guess.');
  process.exit(2);
}
const from = arg('--from', new Date().toISOString().slice(0, 10));
const days = parseInt(arg('--days', '7'), 10);
const showClues = args.includes('--clues');

const lib = path.join(__dirname, '..', 'lib');
if (!fs.existsSync(path.join(lib, 'heritageSchedule.js'))) {
  console.error('lib/heritageSchedule.js not found — run `npm run build` first.');
  process.exit(2);
}
const sched = require(path.join(lib, 'heritageSchedule.js'));

const all = JSON.parse(fs.readFileSync(path.join(__dirname, '..', 'src', 'assets', 'whs_sites.json'), 'utf-8'));
const seen = new Set();
const sites = all.filter((s) => (seen.has(s.siteId) ? false : (seen.add(s.siteId), true)));
const byId = new Map(sites.map((s) => [s.siteId, s]));
const order = sched.rotationOrder(sites);

const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
initializeApp({ credential: applicationDefault(), projectId });
const db = getFirestore();

(async () => {
  const lo = sched.addDays(from, -sched.COLLISION_WINDOW);
  const hi = sched.addDays(from, days + sched.COLLISION_WINDOW);
  const snap = await db.collection('daily_challenge')
    .where('__name__', '>=', lo).where('__name__', '<=', hi).get();
  const docs = new Map(snap.docs.map((d) => [d.id, d.data()]));
  const scheduled = new Map();
  for (const [id, d] of docs) {
    scheduled.set(id, byId.get(d.siteId) || { siteId: d.siteId, countryCode: '', region: '' });
  }

  console.log(`Project ${projectId} — ${days} days from ${from}\n`);
  for (let i = 0; i < days; i++) {
    const date = sched.addDays(from, i);
    const rhythm = sched.rhythmFor(date);
    const doc = docs.get(date);
    let site;
    let status;
    let relaxed = [];
    if (doc) {
      site = byId.get(doc.siteId);
      status = 'generated';
      relaxed = doc.scheduleRelaxed || [];
    } else {
      const without = new Map(scheduled);
      without.delete(date);
      const pick = sched.pickScheduledSite(order, date, without);
      site = pick.site;
      relaxed = pick.relaxed;
      scheduled.set(date, site);
      status = 'projected';
    }
    const name = site ? site.name : `(unknown ${doc && doc.siteId})`;
    const level = site ? sched.levelOf(site) : '?';
    const weekday = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'][sched.weekday(date)];
    console.log(`${date} ${weekday}  [${status}]  ${rhythm.label.padEnd(8)} L${level}  ${site ? site.countryCode : '??'}  ${site ? site.region : ''}`);
    console.log(`   ${name} (${site ? site.siteId : '?'})`);
    if (relaxed.length) console.log(`   rotation relaxed: ${relaxed.join('; ')}`);
    if (doc) {
      const a = doc.clueAudit;
      if (a) {
        console.log(`   audit: ${a.passed ? 'PASS' : 'FAIL'}  source=${a.source} attempts=${a.attempts}`);
        for (const r of a.reasons || []) console.log(`     - ${r}`);
      } else {
        console.log('   audit: none (generated before M376)');
      }
      if (doc.hook) console.log(`   hook: ${doc.hook}`);
      if (doc.nextRegion) console.log(`   nextRegion: ${doc.nextRegion}`);
      if (showClues) (doc.clues || []).forEach((c, k) => console.log(`   ${k + 1}. [${c.type}] ${c.text}`));
    }
    console.log('');
  }
  process.exit(0);
})().catch((e) => { console.error(e); process.exit(1); });
