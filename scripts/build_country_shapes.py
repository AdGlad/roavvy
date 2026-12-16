#!/usr/bin/env python3
"""Country outlines + interior detail, built in ONE pass (M313 follow-up,
owner 2026-12-16 after the Philippines defect).

    python3 scripts/build_country_shapes.py [--only ph,id] [--check-only]

Writes, for every country:
  apps/mobile_flutter/assets/country_paths/<cc>.json   {w, h, polys}
  apps/mobile_flutter/assets/country_detail/<cc>.json  {w, h, borders, rivers}
  design_studio/qa/country_shapes/report.json          per-country checks

Same frame as before (1000 units wide, equirectangular, y down, MIN_HEIGHT,
main-polygon or all-islands bounding box), so existing designs keep their
placement, but:
  * the old 80% "mainland only" rule and the hand-set 0.35-degree overrides
    (Philippines, Indonesia) are gone: every island big enough to see on a
    print is kept (about 1 mm on a 25 cm print);
  * simplification is done once, on the projected multipolygon, with a fixed
    tolerance in output units (0.15% of the width), so islands keep their
    shapes and never overlap;
  * borders and rivers are projected with the same transform and clipped to
    the same shape, so they always sit on the coastline.

Countries still use the old selection where it is about WHAT is shown:
BBOX_FILTER (US without Alaska/Hawaii), FORCE_MAINLAND (Russia) and the
distance filter (France without its overseas regions).

Sources (public domain, Natural Earth 10m), local copy:
  ~/git/natural-earth-geojson/10m/{cultural,physical}/...
"""
import argparse
import json
import math
import os
import sys
from datetime import date

from shapely import affinity
from shapely.geometry import MultiPolygon, Polygon, shape, box
from shapely.ops import unary_union
from shapely.strtree import STRtree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import build_country_paths as bcp  # noqa: E402  (selection rules, frame constants)
import build_country_detail as bcd  # noqa: E402  (border levels, line helpers)

NE = os.path.expanduser('~/git/natural-earth-geojson/10m')
COUNTRIES = f'{NE}/cultural/ne_10m_admin_0_countries.json'
QA_DIR = os.path.join(bcp.ROOT, 'design_studio', 'qa', 'country_shapes')

TOL = 1.5          # simplification tolerance, output units (of 1000)
MIN_ISLAND = 12.0  # smallest island kept, output units^2 (~1 mm at 25 cm)
LINE_TOL = 1.0


# Natural Earth splits some countries' land into separate features. The
# outline is the whole territory people recognise as the country (owner,
# 2026-12-16: "the outline should look like the island"). Keys are the
# country's ADM0_A3, values the extra features merged into its shape.
MERGE = {
    'CYP': ['CYN', 'CNM', 'ESB', 'WSB'],  # N. Cyprus, UN buffer zone, Dhekelia, Akrotiri
    'SOM': ['SOL'],                       # Somaliland
    'KAZ': ['KAB'],                       # Baikonur
    'CUB': ['USG'],                       # Guantanamo Bay
    'IND': ['KAS'],                       # Siachen Glacier
}


def select(mp, iso2):
    """bcp.select_polygons without the 80% rule or the area-fraction cut:
    only the rules about WHICH parts of a country are shown."""
    polys = list(mp.geoms)
    bf = bcp.BBOX_FILTER.get(iso2, {})
    if bf:
        lo, hi = bf.get('lon_min'), bf.get('lon_max')
        kept = [p for p in polys
                if (lo is None or p.centroid.x > lo) and (hi is None or p.centroid.x < hi)]
        polys = kept or polys
    if iso2 in bcp.FORCE_MAINLAND:
        return MultiPolygon([max(polys, key=lambda p: p.area)])
    largest = max(polys, key=lambda p: p.area)
    b = largest.bounds
    gw, gh = max(b[2] - b[0], 0.001), max(b[3] - b[1], 0.001)
    cx, cy = (b[0] + b[2]) / 2, (b[1] + b[3]) / 2
    near = [p for p in polys
            if abs(p.centroid.x - cx) <= bcp.MAX_CANVAS_DIST_FACTOR * gw
            and abs(p.centroid.y - cy) <= bcp.MAX_CANVAS_DIST_FACTOR * gh]
    return MultiPolygon(near or polys)


def frame(mp):
    """Bounds rule of bcp.normalise: all islands when two are similar in
    size, else the largest. Returns (minx, miny, scale, norm_h, y_off)."""
    polys = sorted(mp.geoms, key=lambda p: p.area, reverse=True)
    main = polys[0]
    if len(polys) >= 2 and polys[1].area / main.area >= 0.35:
        b = unary_union(polys).bounds
    else:
        b = main.bounds
    gw, gh = b[2] - b[0], b[3] - b[1]
    scale = bcp.NORM_WIDTH / gw
    norm_h = max(bcp.MIN_HEIGHT, gh * scale)
    return b[0], b[1], scale, norm_h, (norm_h - gh * scale) / 2.0


def to_frame(geom, fr):
    minx, miny, scale, norm_h, y_off = fr
    g = affinity.translate(geom, -minx, -miny)
    g = affinity.scale(g, scale, -scale, origin=(0, 0))
    return affinity.translate(g, 0, norm_h - y_off)


def parts(g):
    if g.is_empty:
        return []
    if isinstance(g, Polygon):
        return [g]
    return [p for q in getattr(g, 'geoms', []) for p in parts(q)]


def build(feature, iso2, borders_by_a3, river_tree, river_geoms, extra=()):
    geom = shape(feature['geometry'])
    if extra:
        geom = unary_union([geom.buffer(0)] + [shape(f['geometry']).buffer(0) for f in extra])
    mp = bcp.to_multipolygon(geom)
    if mp.is_empty:
        return None
    sel = select(mp, iso2)
    fr = frame(sel)
    norm_h = fr[3]
    true_shape = unary_union([p.buffer(0) for p in parts(to_frame(sel, fr))])
    canvas = box(-50, -50, bcp.NORM_WIDTH + 50, norm_h + 50)
    true_shape = true_shape.intersection(canvas)
    simple = true_shape.simplify(TOL, preserve_topology=True)
    polys = [p for p in parts(simple) if p.area >= MIN_ISLAND]
    if not polys:
        polys = [max(parts(simple) or parts(true_shape), key=lambda p: p.area)]
    # Re-frame to everything that is drawn, so a kept island or exclave
    # (Corsica, Cabinda, Jeju) never sits off the print.
    bx0, by0, bx1, by1 = unary_union(polys).bounds
    s2 = bcp.NORM_WIDTH / max(bx1 - bx0, 1e-6)
    norm_h = max(bcp.MIN_HEIGHT, (by1 - by0) * s2)
    y2 = (norm_h - (by1 - by0) * s2) / 2.0

    def reframe(g):
        g = affinity.translate(g, -bx0, -by0)
        g = affinity.scale(g, s2, s2, origin=(0, 0))
        return affinity.translate(g, 0, y2)

    polys = [reframe(p) for p in polys]
    true_shape = reframe(true_shape)
    out_polys = [[[round(x, 1), round(y, 1)] for x, y in p.exterior.coords]
                 for p in sorted(polys, key=lambda p: -p.area)]
    shape_out = unary_union(polys)

    # Detail, same transform, clipped to the drawn shape.
    a3 = feature['properties'].get('ADM0_A3')
    def lines(geoms):
        out = []
        for g in geoms:
            g = reframe(to_frame(g, fr)).intersection(shape_out)
            for ln in bcd.as_lines(g):
                ln = ln.simplify(LINE_TOL, preserve_topology=False)
                pts = [[round(x, 1), round(y, 1)] for x, y in ln.coords]
                if len(pts) >= 2 and ln.length >= 4:
                    out.append(pts)
        return out
    rivers_here = [river_geoms[i] for i in river_tree.query(sel)]
    detail = {'w': bcp.NORM_WIDTH, 'h': round(norm_h, 1),
              'borders': lines(borders_by_a3.get(a3, [])),
              'rivers': lines(rivers_here)}
    paths = {'w': bcp.NORM_WIDTH, 'h': round(norm_h, 1), 'polys': out_polys}

    # QA.
    true_area = true_shape.intersection(box(0, 0, bcp.NORM_WIDTH, norm_h)).area
    drawn = shape_out.area
    slivers = sum(1 for p in polys
                  if p.area > 0 and 4 * math.pi * p.area / (p.length ** 2) < 0.04
                  and p.area > 4 * MIN_ISLAND)
    report = {
        'country': iso2,
        'islands': len(polys),
        'points': sum(len(p) for p in out_polys),
        'area_ratio': round(drawn / true_area, 3) if true_area else None,
        'slivers': slivers,
        'borders': len(detail['borders']),
        'rivers': len(detail['rivers']),
    }
    problems = []
    if report['area_ratio'] is not None and not 0.9 <= report['area_ratio'] <= 1.1:
        problems.append(f"area {report['area_ratio']:.0%} of the real shape")
    if slivers:
        problems.append(f'{slivers} sliver island(s)')
    report['problems'] = problems
    return paths, detail, report


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument('--only', default='')
    ap.add_argument('--check-only', action='store_true')
    a = ap.parse_args()
    only = {c.strip().lower() for c in a.only.split(',') if c.strip()}

    countries = json.load(open(COUNTRIES))['features']
    admin1 = json.load(open(bcd.ADMIN1))['features']
    rivers = [f for f in json.load(open(bcd.RIVERS))['features']
              if f.get('geometry')
              and (f['properties'].get('scalerank') or 99) <= bcd.MAX_RIVER_RANK]
    borders_by_a3 = bcd.coarsest_borders(admin1)
    river_geoms = [shape(f['geometry']) for f in rivers]
    river_tree = STRtree(river_geoms)

    detail_dir = os.path.join(bcp.APP_ASSETS, 'country_detail')
    os.makedirs(detail_dir, exist_ok=True)
    os.makedirs(QA_DIR, exist_ok=True)
    existing = {f[:-5] for f in os.listdir(bcp.COUNTRY_OUT)
                if f.endswith('.json') and not f.startswith('_')}
    reports, seen = [], set()
    for feature in countries:
        p = feature['properties']
        iso2 = (p.get('ISO_A2') or '').strip()
        if iso2 in ('-99', '', 'X1'):
            iso2 = (p.get('ISO_A2_EH') or '').strip()
        if iso2 in ('-99', '', 'X1'):
            iso2 = bcd.A3_TO_A2.get(p.get('ADM0_A3'), '')
        iso2 = iso2.lower()
        if not iso2 or iso2 in seen or iso2 not in existing:
            continue  # only countries that already have an outline
        if only and iso2 not in only:
            continue
        seen.add(iso2)
        by_a3 = {f['properties'].get('ADM0_A3'): f for f in countries}
        extra = [by_a3[a] for a in MERGE.get(p.get('ADM0_A3'), []) if a in by_a3]
        res = build(feature, iso2, borders_by_a3, river_tree, river_geoms, extra)
        if res is None:
            continue
        paths, detail, report = res
        reports.append(report)
        if not a.check_only:
            with open(os.path.join(bcp.COUNTRY_OUT, f'{iso2}.json'), 'w') as f:
                json.dump(paths, f, separators=(',', ':'))
            with open(os.path.join(detail_dir, f'{iso2}.json'), 'w') as f:
                json.dump(detail, f, separators=(',', ':'))

    if not a.check_only and not only:
        meta_path = os.path.join(bcp.COUNTRY_OUT, '_meta.json')
        meta = json.load(open(meta_path)) if os.path.exists(meta_path) else {}
        meta.update({'source': 'ne_10m_admin_0_countries', 'built': str(date.today()),
                     'builder': 'scripts/build_country_shapes.py',
                     'count': len(existing)})
        json.dump(meta, open(meta_path, 'w'), indent=2)

    missing = sorted(existing - seen)
    flagged = [r for r in reports if r['problems']]
    with open(os.path.join(QA_DIR, 'report.json'), 'w') as f:
        json.dump({'built': str(date.today()), 'countries': len(reports),
                   'not_in_source': missing, 'flagged': flagged,
                   'all': reports}, f, indent=1)
    print(f'{len(reports)} countries; {len(flagged)} flagged; '
          f'{len(missing)} outlines not in the 10m source: {", ".join(missing)}')
    for r in flagged:
        print(f"  {r['country']}: {'; '.join(r['problems'])} "
              f"(islands {r['islands']}, points {r['points']})")
    return 0


if __name__ == '__main__':
    sys.exit(main())
