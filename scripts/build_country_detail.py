#!/usr/bin/env python3
"""M313 (ADR-194): interior detail lines for every country outline.

    python3 scripts/build_country_detail.py [--only us,au]

For each `apps/mobile_flutter/assets/country_paths/<cc>.json`, writes
`apps/mobile_flutter/assets/country_detail/<cc>.json`:

    {"w": 1000, "h": <same as the outline>,
     "borders": [[[x, y], ...], ...],   # state / province boundaries
     "rivers":  [[[x, y], ...], ...]}   # major rivers (scalerank <= 6)

The lines are clipped to the country and projected with exactly the same
polygon selection, simplification and bounding box as
`build_country_paths.py` (imported, not copied), so they sit on the outline.
A country whose recomputed frame does not match its outline file is skipped
and reported, never written misaligned.

Sources (public domain, Natural Earth 10m, local copy):
  ~/git/natural-earth-geojson/10m/cultural/ne_10m_admin_0_countries.json
  ~/git/natural-earth-geojson/10m/cultural/ne_10m_admin_1_states_provinces_lines.json
  ~/git/natural-earth-geojson/10m/physical/ne_10m_rivers_lake_centerlines.json
"""
import argparse
import json
import os
import sys

from shapely.geometry import shape, LineString, MultiLineString
from shapely.ops import unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_country_paths as bcp  # noqa: E402  (same selection + frame)

NE = os.path.expanduser('~/git/natural-earth-geojson/10m')
COUNTRIES = f'{NE}/cultural/ne_10m_admin_0_countries.json'
ADMIN1 = f'{NE}/cultural/ne_10m_admin_1_states_provinces_lines.json'
RIVERS = f'{NE}/physical/ne_10m_rivers_lake_centerlines.json'
OUT = os.path.join(bcp.APP_ASSETS, 'country_detail')
MAX_RIVER_RANK = 6


def frame(mp):
    """The (bounds, scale, norm_h, y_offset) `bcp.normalise` uses for mp."""
    polys = sorted(mp.geoms, key=lambda p: p.area, reverse=True)
    main = polys[0]
    if len(polys) >= 2 and polys[1].area / main.area >= 0.35:
        b = unary_union(polys).bounds
    else:
        b = main.bounds
    gw, gh = b[2] - b[0], b[3] - b[1]
    scale = bcp.NORM_WIDTH / gw
    norm_h = max(bcp.MIN_HEIGHT, gh * scale)
    return b, scale, norm_h, (norm_h - gh * scale) / 2.0


def project(lines, b, scale, norm_h, y_off, tol):
    out = []
    for ln in lines:
        if tol > 0:
            ln = ln.simplify(tol, preserve_topology=False)
        pts = [[round((x - b[0]) * scale, 1),
                round(norm_h - ((y - b[1]) * scale + y_off), 1)]
               for x, y in ln.coords]
        if len(pts) >= 2:
            out.append(pts)
    return out


# Countries whose ISO_A2 is -99 in Natural Earth.
A3_TO_A2 = {'FRA': 'fr', 'NOR': 'no', 'KOS': 'xk'}

# Coarse boundary classes, preferred over the fine admin-1 lines when a
# country has them (France's 13 regions, not its 96 departments; the UK's
# nations, not its ~200 council areas).
COARSE = ('Admin-1 region boundary', 'Admin-1 statistical meta bounds')


def coarsest_borders(features):
    """Per country (adm0_a3), the boundary lines of its coarsest level."""
    by = {}
    for f in features:
        if not f.get('geometry'):
            continue
        pr = f['properties']
        if (pr.get('scalerank') or 0) >= 9:
            continue  # odd / maritime pieces
        by.setdefault(pr.get('adm0_a3'), []).append(f)
    out = {}
    for a3, fs in by.items():
        coarse = [f for f in fs if f['properties'].get('featurecla') in COARSE]
        if coarse:
            fs = coarse
        else:
            top = min(f['properties'].get('min_zoom') or 99 for f in fs)
            fs = [f for f in fs if (f['properties'].get('min_zoom') or 99) <= top]
        out[a3] = [shape(f['geometry']) for f in fs]
    return out


def poly_area(pts):
    return abs(sum(pts[i][0] * pts[i - 1][1] - pts[i - 1][0] * pts[i][1]
                   for i in range(len(pts)))) / 2


def box(pts):
    xs, ys = [p[0] for p in pts], [p[1] for p in pts]
    return min(xs), min(ys), max(xs), max(ys)


def as_lines(g):
    if g.is_empty:
        return []
    if isinstance(g, LineString):
        return [g]
    if isinstance(g, MultiLineString):
        return list(g.geoms)
    if hasattr(g, 'geoms'):
        return [x for part in g.geoms for x in as_lines(part)]
    return []


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', default='')
    a = ap.parse_args()
    only = {c.strip().lower() for c in a.only.split(',') if c.strip()}

    countries = json.load(open(COUNTRIES))['features']
    admin1 = json.load(open(ADMIN1))['features']
    rivers = [f for f in json.load(open(RIVERS))['features'] if f.get('geometry')
              and (f['properties'].get('scalerank') or 99) <= MAX_RIVER_RANK]
    border_by_a3 = coarsest_borders(admin1)
    river_geoms = [shape(f['geometry']) for f in rivers]
    river_tree = STRtree(river_geoms)

    os.makedirs(OUT, exist_ok=True)
    written, skipped, seen = 0, [], set()
    for feature in countries:
        p = feature['properties']
        iso2 = (p.get('ISO_A2') or '').strip()
        if iso2 in ('-99', '', 'X1'):
            iso2 = (p.get('ISO_A2_EH') or '').strip()
        if iso2 in ('-99', '', 'X1'):
            iso2 = A3_TO_A2.get(p.get('ADM0_A3'), '')
        iso2 = iso2.lower()
        if iso2 in bcp.SKIP_CODES or iso2 in seen or p.get('CONTINENT') == 'Antarctica':
            continue
        if only and iso2 not in only:
            continue
        outline_file = os.path.join(bcp.COUNTRY_OUT, f'{iso2}.json')
        if not os.path.exists(outline_file):
            continue
        mp = bcp.to_multipolygon(shape(feature['geometry']))
        if mp.is_empty:
            continue
        seen.add(iso2)
        selected = bcp.select_polygons(mp, iso2, iso2 in bcp.FORCE_MAINLAND,
                                       iso2 in bcp.FORCE_MULTI,
                                       bcp.BBOX_FILTER.get(iso2, {}))
        if iso2 in bcp.EPSILON_OVERRIDES:
            eps = bcp.EPSILON_OVERRIDES[iso2]
        else:
            main_poly = max(selected.geoms, key=lambda q: q.area)
            gw = main_poly.bounds[2] - main_poly.bounds[0]
            eps = max(bcp.AUTO_EPSILON_MIN, min(bcp.AUTO_EPSILON_MAX, gw / bcp.AUTO_EPSILON_SCALE))
        simplified = bcp.simplify_polygons(selected, eps)
        b, scale, norm_h, y_off = frame(simplified)

        have = json.load(open(outline_file))
        # Register to the stored outline: map our main landmass's box onto
        # the outline file's largest polygon (the stored outlines came from a
        # slightly different data copy, ~1% off).
        main_poly = max(simplified.geoms, key=lambda q: q.area)
        mine = project([main_poly.exterior], b, scale, norm_h, y_off, 0)[0]
        theirs = max(have['polys'], key=poly_area)
        mx0, my0, mx1, my1 = box(mine)
        tx0, ty0, tx1, ty1 = box(theirs)
        if mx1 <= mx0 or my1 <= my0:
            skipped.append(f'{iso2}: empty main polygon')
            continue
        sx, sy = (tx1 - tx0) / (mx1 - mx0), (ty1 - ty0) / (my1 - my0)
        if abs(sx - 1) > 0.08 or abs(sy - 1) > 0.08:
            skipped.append(f'{iso2}: outline does not match (scale {sx:.2f}, {sy:.2f})')
            continue

        def fit(lines):
            return [[[round(tx0 + (x - mx0) * sx, 1), round(ty0 + (y - my0) * sy, 1)]
                     for x, y in ln] for ln in lines]

        area = selected.buffer(0)
        tol = eps * 0.5
        borders = []
        for g in border_by_a3.get(p.get('ADM0_A3'), []):
            borders += as_lines(g.intersection(area))
        rivs = []
        for i in river_tree.query(area):
            rivs += as_lines(river_geoms[i].intersection(area))
        data = {
            'w': bcp.NORM_WIDTH,
            'h': have['h'],
            'borders': fit(project(borders, b, scale, norm_h, y_off, tol)),
            'rivers': fit(project(rivs, b, scale, norm_h, y_off, tol)),
        }
        with open(os.path.join(OUT, f'{iso2}.json'), 'w') as f:
            json.dump(data, f, separators=(',', ':'))
        written += 1

    print(f'country_detail: {written} written')
    for s in skipped:
        print('  skipped', s)
    return 0


if __name__ == '__main__':
    sys.exit(main())
