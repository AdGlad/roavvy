#!/usr/bin/env python3
"""
Adds `difficultyLevel` (1-5) and `aliases` to every whs_sites.json entry
(M376, ADR-200). Difficulty comes from an OFFLINE popularity signal snapshotted
once into `popularity_snapshot.json` next to this script. Cloud Functions never
call external APIs — they only read the committed JSON.

Popularity signal: the Wikidata *sitelinks* count of each site's item — how
many Wikipedia (and sister-project) language editions have an article about
it. Famous sites (Taj Mahal, Colosseum) have 100+; obscure ones a handful.
One SPARQL query, no rate limits. (A first version used English Wikipedia
page views via `prop=pageviews`, but that API throttled the 50 requests to a
crawl, so sitelinks are the committed signal.)

Steps
  1. Wikidata SPARQL: every item with a UNESCO World Heritage Site ID (P757),
     its sitelinks count and its English Wikipedia article (if any).
  2. Popularity per siteId = max sitelinks over its Wikidata listing items
     and their parts (P361 part-of / P527 has-part). No item -> 0.
  3. Rank unique sites by popularity (ties: earlier inscription year first,
     then siteId) and cut into levels:
        1 = top 12% (famous, Sunday showcase), 2 = next 18%, 3 = next 30%,
        4 = next 22%, 5 = bottom 18%.
  4. `aliases` = the English Wikipedia title of the listing item and of its
     most-linked part when that part is the main signal (e.g. "Machu
     Picchu"), when they differ from the UNESCO name. Used by the clue guard
     rails.

Field names: `difficultyLevel` (int) — NOT `difficulty`, because released
apps parse `WorldHeritageSite.difficulty` as a String.

Usage (from the repo root):
    python3 tools/whs_difficulty/whs_difficulty.py            # fetch + write
    python3 tools/whs_difficulty/whs_difficulty.py --offline  # reuse snapshot
Writes both copies (app asset + functions asset) so they stay identical.
"""

import argparse
import json
import os
import re
import time
import urllib.parse
import urllib.request

_SCRIPT_DIR = os.path.dirname(os.path.abspath(__file__))
_REPO_ROOT = os.path.dirname(os.path.dirname(_SCRIPT_DIR))
_TARGETS = [
    os.path.join(_REPO_ROOT, 'apps', 'mobile_flutter', 'assets', 'geodata', 'whs_sites.json'),
    os.path.join(_REPO_ROOT, 'apps', 'functions', 'src', 'assets', 'whs_sites.json'),
]
_SNAPSHOT = os.path.join(_SCRIPT_DIR, 'popularity_snapshot.json')
_UA = 'whs-difficulty-script/1.0 (offline dataset build)'

# Cumulative upper bounds of each level as a fraction of the ranked list.
_LEVEL_CUTS = [(0.12, 1), (0.30, 2), (0.60, 3), (0.82, 4), (1.01, 5)]


def _get_json(url, data=None, headers=None, retries=3):
    h = {'User-Agent': _UA}
    h.update(headers or {})
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, data=data, headers=h)
            with urllib.request.urlopen(req, timeout=90) as resp:
                return json.loads(resp.read().decode('utf-8'))
        except Exception as e:  # noqa: BLE001
            if attempt == retries - 1:
                raise
            print(f'  retry {attempt + 1}: {e}')
            time.sleep(5 * (attempt + 1))


def fetch_wikidata():
    """Rows (siteId, kind, sitelinks, enwiki title) for every P757 item
    ('self') and its parts ('part': items that are P361 part of it, or that
    it lists with P527 has part). Parts catch sites whose UNESCO listing item
    is thin while the famous monument is a separate item (e.g. "Palace and
    Gardens of Schönbrunn" vs "Schönbrunn Palace")."""
    # Three small queries (one big UNION times out on the public endpoint).
    link = '''?rel wikibase:sitelinks ?links .
  OPTIONAL { ?article schema:about ?rel ;
             schema:isPartOf <https://en.wikipedia.org/> . }'''
    queries = [
        ('self', f'SELECT ?whs ?links ?article WHERE {{ ?rel wdt:P757 ?whs . {link} }}'),
        ('part', f'SELECT ?whs ?links ?article WHERE {{ ?item wdt:P757 ?whs . ?rel wdt:P361 ?item . {link} }}'),
        ('part', f'SELECT ?whs ?links ?article WHERE {{ ?item wdt:P757 ?whs ; wdt:P527 ?rel . {link} }}'),
    ]
    rows = []
    for kind, query in queries:
        body = urllib.parse.urlencode({'query': query}).encode()
        res = _get_json('https://query.wikidata.org/sparql', data=body, headers={
            'Accept': 'application/sparql-results+json',
            'Content-Type': 'application/x-www-form-urlencoded',
        })
        n = 0
        for b in res['results']['bindings']:
            m = re.match(r'\d+', b['whs']['value'])
            if not m:
                continue
            title = None
            if 'article' in b:
                title = urllib.parse.unquote(b['article']['value'].rsplit('/wiki/', 1)[1]).replace('_', ' ')
            rows.append((m.group(0), kind, int(b['links']['value']), title))
            n += 1
        print(f'  {kind}: {n} rows')
    return rows


def build_snapshot():
    print('Wikidata ...')
    rows = fetch_wikidata()
    print(f'  {len(rows)} rows')
    by_site = {}
    for site_id, kind, links, title in rows:
        cur = by_site.setdefault(site_id, {'views': 0, 'article': None, 'topPart': None, '_part': -1, '_self': -1})
        cur['views'] = max(cur['views'], links)
        if kind == 'self' and title and links > cur['_self']:
            cur['article'], cur['_self'] = title, links
        if kind == 'part' and title and links > cur['_part']:
            cur['topPart'], cur['_part'] = title, links
    for v in by_site.values():
        # Keep the most-linked part only when it is the main signal (a famous monument).
        if v['_part'] < v['views'] or v['_part'] <= v['_self']:
            v['topPart'] = None
        del v['_part'], v['_self']
    snap = {
        'source': 'Wikidata sitelinks count (language editions with an article) per UNESCO WHS id (P757): '
                  'max over the listing item and its parts (P361/P527). Stored under "views" as the popularity score.',
        'fetchedAt': time.strftime('%Y-%m-%d'),
        'sites': dict(sorted(by_site.items(), key=lambda kv: int(kv[0]))),
    }
    with open(_SNAPSHOT, 'w', encoding='utf-8') as f:
        json.dump(snap, f, ensure_ascii=False, indent=1)
    return snap


def _norm(s):
    return re.sub(r'[^a-z0-9]+', ' ', s.lower()).strip()


def _num(site_id):
    m = re.match(r'\d+', site_id)
    return int(m.group(0)) if m else 0


def apply(snap):
    with open(_TARGETS[0], encoding='utf-8') as f:
        sites = json.load(f)
    pop = snap['sites']
    unique_ids = sorted({s['siteId'] for s in sites})
    # Ties (e.g. many 0s) break by siteId so the result is deterministic.
    year = {x['siteId']: x.get('inscriptionYear', 9999) for x in sites}
    ranked = sorted(unique_ids, key=lambda i: (-pop.get(i, {}).get('views', 0), year[i], _num(i), i))
    level = {}
    n = len(ranked)
    for rank, sid in enumerate(ranked):
        frac = rank / n
        level[sid] = next(lv for cut, lv in _LEVEL_CUTS if frac < cut)
    missing = 0
    for s in sites:
        sid = s['siteId']
        if sid not in pop:
            missing += 1
        s['difficultyLevel'] = level[sid]
        info = pop.get(sid) or {}
        aliases = []
        for art in (info.get('article'), info.get('topPart')):
            if not art:
                continue
            clean = re.sub(r'\s*\([^)]*\)$', '', art)  # drop "(...)" suffixes
            if _norm(clean) and _norm(clean) != _norm(s['name']) and clean not in aliases:
                aliases.append(clean)
        s['aliases'] = aliases
    for path in _TARGETS:
        with open(path, 'w', encoding='utf-8') as f:
            json.dump(sites, f, ensure_ascii=False, separators=(',', ':'))
    counts = {lv: sum(1 for v in level.values() if v == lv) for lv in range(1, 6)}
    print(f'Wrote {len(sites)} entries ({n} unique) to {len(_TARGETS)} files. '
          f'Levels {counts}. Entries without Wikidata match: {missing}.')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--offline', action='store_true', help='reuse popularity_snapshot.json')
    args = ap.parse_args()
    if args.offline:
        with open(_SNAPSHOT, encoding='utf-8') as f:
            snap = json.load(f)
    else:
        snap = build_snapshot()
    apply(snap)


if __name__ == '__main__':
    main()
