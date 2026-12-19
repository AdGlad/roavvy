"""
Roavvy Quokka Mascot — Lottie Animation Generator (v3, chibi mascot)

A vector, chibi take on the Roavvy mascot art in
apps/mobile_flutter/assets/mascot/quokka_*.png: big head, glossy eyes with a
white rim, shiny dark nose, open smile with buck teeth, cream muzzle, rosy
cheeks, navy Roavvy bandana with the orange pin, dark paws and a thin tail.
It is drawn to read at the Journey guide's 64 px.

Run:      python3 tools/quokka_anim/gen_quokka_lottie.py
Preview:  open tools/quokka_anim/preview.html (serve the repo root)

Canvas 200x200 @ 30 fps. Everything hangs off a Root null at the feet, so
hops, squash and sway pivot from the ground.
"""

import json
import math
import os

OUT = os.path.join(os.path.dirname(__file__),
                   '../../apps/mobile_flutter/assets/lottie')
FPS = 30


# ── Palette ───────────────────────────────────────────────────────────────────
def rgb(h):
    h = h.lstrip('#')
    return [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)] + [1]


C = dict(
    fur=rgb('#C97F45'),        # warm caramel
    furLight=rgb('#E2A468'),   # belly / highlight
    furDark=rgb('#A3612E'),    # ear inner, shading
    muzzle=rgb('#F0C795'),     # cream muzzle
    outline=rgb('#5E3417'),    # toon outline
    eye=rgb('#2A170D'),
    white=rgb('#FFFFFF'),
    nose=rgb('#2E1A12'),
    mouth=rgb('#5A1E1A'),
    tongue=rgb('#F07C7C'),
    teeth=rgb('#FFFBF2'),
    cheek=rgb('#FF8F8F'),
    paw=rgb('#5B3420'),
    tail=rgb('#7A4524'),
    navy=rgb('#1F2D4A'),
    navyLight=rgb('#33476E'),
    navyDark=rgb('#121B30'),
    orange=rgb('#F7941D'),
    gold=rgb('#FFC93C'),
    teal=rgb('#2EC4B6'),
    pink=rgb('#FF6B8B'),
    bubble=rgb('#FFFFFF'),
    bubbleLine=rgb('#C9B8A6'),
)
OW = 3.0  # outline width


# ── Lottie primitives ─────────────────────────────────────────────────────────
def P(v):
    return {"a": 0, "k": v}


EASES = {
    'io': ((0.42, 0.0), (0.58, 1.0)),
    'out': ((0.2, 0.8), (0.3, 1.0)),
    'in': ((0.55, 0.0), (1.0, 0.45)),
    'back': ((0.34, 1.56), (0.64, 1.0)),
    'lin': ((0.0, 0.0), (1.0, 1.0)),
}


def A(kfs):
    """kfs: [(frame, value[, ease])]. ease applies to the segment after it."""
    out = []
    for i, kf in enumerate(kfs):
        t, v = kf[0], kf[1]
        ease = kf[2] if len(kf) > 2 else 'io'
        e = {"t": t, "s": v if isinstance(v, list) else [v]}
        if i < len(kfs) - 1:
            if ease == 'hold':
                e["h"] = 1
            else:
                (ox, oy), (ix, iy) = EASES[ease]
                e["o"] = {"x": [ox], "y": [oy]}
                e["i"] = {"x": [ix], "y": [iy]}
        out.append(e)
    return {"a": 1, "k": out}


def prop(v):
    """Static value, or animated if given a list of keyframe tuples."""
    if isinstance(v, dict) and 'a' in v:
        return v  # already a Lottie property
    if isinstance(v, list) and v and isinstance(v[0], tuple):
        return A(v)
    return P(v)


def el(x, y, w, h):
    return {"ty": "el", "d": 1, "p": P([x, y]), "s": P([w, h])}


def rc(x, y, w, h, r=0):
    return {"ty": "rc", "d": 1, "p": P([x, y]), "s": P([w, h]), "r": P(r)}


def sh(pts, closed=True):
    """pts: [(x, y, in_dx, in_dy, out_dx, out_dy)] or [(x, y)] for corners."""
    v, i, o = [], [], []
    for p in pts:
        v.append([p[0], p[1]])
        if len(p) == 6:
            i.append([p[2], p[3]])
            o.append([p[4], p[5]])
        else:
            i.append([0, 0])
            o.append([0, 0])
    return {"ty": "sh", "d": 1, "ks": P({"v": v, "i": i, "o": o, "c": closed})}


def fl(c, o=100):
    return {"ty": "fl", "c": P(c), "o": P(o), "r": 1}


def st(c, w=OW, o=100):
    return {"ty": "st", "c": P(c), "o": P(o), "w": P(w), "lc": 2, "lj": 2}


def gr(items, nm="g", p=(0, 0), a=(0, 0), s=(100, 100), r=0, o=100):
    tr = {"ty": "tr", "p": prop(list(p) if not isinstance(p, list) else p),
          "a": P(list(a)), "s": prop(list(s) if not isinstance(s, list) else s),
          "r": prop(r), "o": prop(o), "sk": P(0), "sa": P(0)}
    return {"ty": "gr", "nm": nm, "it": list(items) + [tr]}


def layer(nm, shapes=None, p=(0, 0), a=(0, 0), s=(100, 100), r=0, o=100,
          parent=None):
    lay = {
        "ddd": 0, "ty": 4 if shapes is not None else 3, "nm": nm, "sr": 1,
        "ks": {"p": prop(list(p) if isinstance(p, tuple) else p),
               "a": P(list(a)),
               "s": prop(list(s) if isinstance(s, tuple) else s),
               "r": prop(r), "o": prop(o)},
        "ao": 0, "st": 0, "bm": 0,
    }
    if shapes is not None:
        lay["shapes"] = shapes
    if parent is not None:
        lay["parent"] = parent
    return lay


# ── Character parts (root-local coords: origin = ground centre, y up = −) ────
HEAD_C = (0, -108)
HEAD_W, HEAD_H = 124, 104
NECK = (0, -60)
EYE_Y = -110
EYE_DX = 25
SHOULDER = (33, -60)
ARM_LEN = 34


def ear_shapes(side):
    x = -44 * side
    return [
        gr([el(0, 2, 19, 21), fl(C['furDark'])], "inner", p=(x, -146)),
        gr([el(0, 0, 36, 36), fl(C['fur']), st(C['outline'])], "outer",
           p=(x, -146)),
    ]


def head_shapes(mouth='open'):
    hx, hy = HEAD_C
    items = []
    # Brows: small happy arcs.
    for side in (-1, 1):
        x = EYE_DX * side
        items.append(gr([
            sh([(x - 7 * side, -127, 0, 0, 3 * side, -4),
                (x + 7 * side, -129, -4 * side, -3, 0, 0)], closed=False),
            st(C['outline'], 2.6)], "brow"))
    # Nose with a shine.
    items.append(gr([el(-4, -100, 7, 3.6), fl(C['white'], 75)], "noseShine"))
    items.append(gr([
        sh([(-11, -99, 0, -5, 0, 5), (0, -89, -7, 0, 7, 0),
            (11, -99, 0, 5, 0, -5), (0, -105, 8, 0, -8, 0)]),
        fl(C['nose'])], "nose"))
    # Mouth.
    if mouth == 'open':
        items.append(gr([rc(-3.1, -84.2, 5.6, 6.4, 1.6), rc(3.1, -84.2, 5.6, 6.4, 1.6),
                         fl(C['teeth']), st(C['outline'], 1.2)], "teeth"))
        items.append(gr([el(0, -75.5, 13, 7), fl(C['tongue'])], "tongue"))
        items.append(gr([
            sh([(-15, -88, 0, 0, 9, 2.5), (15, -88, -9, 2.5, 0, 9),
                (0, -71, 10, 0, -10, 0)]),
            fl(C['mouth']), st(C['outline'], 2.4)], "mouth"))
    elif mouth == 'smile':
        items.append(gr([
            sh([(-11, -86, 0, 0, 1, 4), (0, -85, -4, 5, 4, 5),
                (11, -86, -1, 4, 0, 0)], closed=False),
            st(C['outline'], 2.6)], "smile"))
    elif mouth == 'o':
        items.append(gr([el(0, -80, 9, 10), fl(C['mouth']),
                         st(C['outline'], 2.2)], "oh"))
    items.append(gr([sh([(0, -89), (0, -87)], closed=False),
                     st(C['outline'], 2.2)], "philtrum"))
    # Cheeks.
    for side in (-1, 1):
        items.append(gr([el(43 * side, -88, 17, 10), fl(C['cheek'], 55)],
                        "cheek"))
    # Muzzle.
    items.append(gr([el(0, -86, 60, 40), fl(C['muzzle'])], "muzzle"))
    # Soft forehead highlight.
    items.append(gr([el(-16, -140, 46, 20), fl(C['furLight'], 45)], "shine"))
    # Head base.
    items.append(gr([el(hx, hy, HEAD_W, HEAD_H), fl(C['fur']),
                     st(C['outline'])], "head"))
    return items


def eye_shapes():
    items = []
    for side in (-1, 1):
        x = EYE_DX * side
        items += [
            gr([el(x - 4.8, EYE_Y + 6.5, 4, 4), fl(C['white'], 90)], "hl2"),
            gr([el(x + 4, EYE_Y - 5, 9, 9), fl(C['white'])], "hl1"),
            gr([el(x, EYE_Y + 1.2, 21, 24), fl(C['eye'])], "pupil"),
            gr([el(x, EYE_Y, 27, 30), fl(C['white']), st(C['outline'], 2)],
               "rim"),
        ]
    return items


def closed_eye_shapes():
    """Happy ^ ^ eyes for celebrate peaks."""
    items = []
    for side in (-1, 1):
        x = EYE_DX * side
        items.append(gr([sh([(x - 9, EYE_Y + 3, 0, 0, 3, -9),
                             (x + 9, EYE_Y + 3, -3, -9, 0, 0)], closed=False),
                         st(C['eye'], 4)], "happy"))
    return items


def bandana_shapes():
    return [
        # Roavvy pin.
        gr([el(0, -51, 3.6, 3.6), fl(C['white'])], "pinDot"),
        gr([sh([(0, -42), (-4.6, -49.5, 0, 3, 0, -3.5),
                (0, -55.5, -3, 0, 3, 0), (4.6, -49.5, 0, -3.5, 0, 3)]),
            fl(C['orange'])], "pin"),
        gr([sh([(-30, -63), (30, -63), (8, -48)], closed=True),
            fl(C['navyLight'], 70)], "fold"),
        gr([sh([(-42, -66, 0, 0, 20, 8), (42, -66, -20, 8, 0, 0),
                (4, -32, 9, -14, -4, 3), (-4, -32, 4, 3, -9, -14)]),
            fl(C['navy']), st(C['navyDark'], 2.4)], "scarf"),
    ]


def arm_shapes():
    # Drawn hanging down from the pivot at (0,0).
    return [
        gr([el(-4, ARM_LEN - 2, 3, 4), el(0, ARM_LEN - 0.5, 3, 4),
            el(4, ARM_LEN - 2, 3, 4), fl(C['outline'], 45)], "toes"),
        gr([el(0, ARM_LEN - 5, 17, 15), fl(C['paw']), st(C['outline'], 2.4)],
           "paw"),
        gr([rc(0, ARM_LEN / 2 - 4, 16, ARM_LEN, 8), fl(C['fur']),
            st(C['outline'])], "arm"),
    ]


def foot_shapes():
    return [gr([el(0, 0, 30, 15), fl(C['paw']), st(C['outline'], 2.6)], "foot")]


def body_shapes():
    return [
        gr([el(0, -34, 54, 50), fl(C['furLight'])], "belly"),
        gr([sh([(0, -84, -26, 0, 26, 0), (44, -40, 0, -26, 0, 22),
                (0, -5, 30, 0, -30, 0), (-44, -40, 0, 22, 0, -26)]),
            fl(C['fur']), st(C['outline'])], "body"),
    ]


def tail_shapes():
    return [gr([sh([(0, 0, 0, 0, -16, 4), (-40, 4, 14, 4, -8, -2),
                    (-48, -8, 0, 6, 0, 0)], closed=False),
                 st(C['tail'], 8)], "tail"),
            gr([sh([(0, 0, 0, 0, -16, 4), (-40, 4, 14, 4, -8, -2),
                    (-48, -8, 0, 6, 0, 0)], closed=False),
                st(C['outline'], 12)], "tailLine")]


# ── Props ─────────────────────────────────────────────────────────────────────
def star(r, c):
    k = r * 0.32
    return [sh([(0, -r), (k, -k), (r, 0), (k, k), (0, r), (-k, k), (-r, 0),
                (-k, -k)]), fl(c)]


def sparkle_layer(nm, x, y, r, c, t0, dur=18):
    t1, t2 = t0 + dur * 0.4, t0 + dur
    return layer(nm, [gr(star(r, c), "star")], p=(x, y),
                 s=[(0, [0, 0], 'hold'), (t0, [0, 0], 'back'),
                    (t1, [100, 100]), (t2, [0, 0])],
                 r=[(t0, 0, 'lin'), (t2, 90)])


def confetti_layer(nm, x0, y0, dx, dy, c, t0, shape='rc', rot=360, dur=28):
    item = rc(0, 0, 7, 4, 1) if shape == 'rc' else el(0, 0, 6, 6)
    return layer(nm, [gr([item, fl(c)], "bit")],
                 p=[(0, [x0, y0], 'hold'), (t0, [x0, y0], 'out'),
                    (t0 + dur, [x0 + dx, y0 + dy])],
                 r=[(t0, 0, 'lin'), (t0 + dur, rot)],
                 o=[(0, 0, 'hold'), (t0, 100, 'hold'), (t0 + dur - 8, 100),
                    (t0 + dur, 0)])


def note_layer(nm, x, y, c, t0, dur=36, drift=10):
    shapes = [gr([el(0, 0, 9, 7), rc(3.6, -8, 2.2, 16, 0),
                  sh([(4.5, -16), (11, -12, 0, -3, 0, 0), (4.5, -11)]),
                  fl(c)], "note", r=-15)]
    return layer(nm, shapes,
                 p=[(t0, [x, y], 'out'), (t0 + dur, [x + drift, y - 34])],
                 s=[(t0, [0, 0], 'back'), (t0 + 8, [100, 100], 'hold'),
                    (t0 + dur, [100, 100])],
                 o=[(t0, 100, 'hold'), (t0 + dur - 10, 100), (t0 + dur, 0)])


# ── Rig assembler ─────────────────────────────────────────────────────────────
def rest(side):
    """Resting arm angle: paws held on the tummy."""
    return 34 * side  # paws tilt inward onto the tummy


def build(name, op, *, root=None, body=None, head=None, eyes=None,
          ears=None, arms=None, feet=None, tail=None, mouth='open',
          happy_eyes=None, props=(), back_props=(), arm_front=None, root_xy=(100, 186),
          root_scale=100):
    """Assemble one animation. Each override is a transform dict for a part.

    arms / ears / feet: {side: {...}} with side −1 = viewer's left.
    happy_eyes: opacity keyframes for ^ ^ eyes (open eyes get the inverse).
    """
    root = root or {}
    ind = iter(range(1, 100))
    ids = {}

    def nid(k):
        ids[k] = next(ind)
        return ids[k]

    L = {}
    rx, ry = root_xy
    L['root'] = layer("Root", None,
                      p=root.get('p', (rx, ry)), a=(0, 0),
                      s=root.get('s', (root_scale, root_scale)),
                      r=root.get('r', 0))
    L['root']['ind'] = nid('root')

    b = body or {}
    L['body'] = layer("Body", body_shapes(), p=b.get('p', (0, 0)),
                      s=b.get('s', (100, 100)), r=b.get('r', 0),
                      parent=ids['root'])
    L['body']['ind'] = nid('body')

    t = tail or {}
    L['tail'] = layer("Tail", tail_shapes(), p=(-30, -16), a=(0, 0),
                      r=t.get('r', 0), parent=ids['body'])
    L['tail']['ind'] = nid('tail')

    h = head or {}
    L['head'] = layer("Head", head_shapes(mouth), p=h.get('p', NECK), a=NECK,
                      r=h.get('r', 0), s=h.get('s', (100, 100)),
                      parent=ids['body'])
    L['head']['ind'] = nid('head')

    e = eyes or {}
    L['eyes'] = layer("Eyes", eye_shapes(), p=e.get('p', (0, EYE_Y)),
                      a=(0, EYE_Y), s=e.get('s', (100, 100)),
                      o=e.get('o', 100), parent=ids['head'])
    L['eyes']['ind'] = nid('eyes')
    if happy_eyes:
        L['eyes']['ks']['o'] = A([(f, 100 - v, 'hold') for f, v in happy_eyes])
        L['happy'] = layer("HappyEyes", closed_eye_shapes(),
                           o=A([(f, v, 'hold') for f, v in happy_eyes]),
                           parent=ids['head'])
        L['happy']['ind'] = nid('happy')

    for side, key in ((-1, 'earL'), (1, 'earR')):
        er = (ears or {}).get(side, {})
        px = -44 * side
        L[key] = layer("Ear", ear_shapes(side), p=(px, -134), a=(px, -134),
                       r=er.get('r', 0), parent=ids['head'])
        L[key]['ind'] = nid(key)

    L['bandana'] = layer("Bandana", bandana_shapes(), parent=ids['body'])
    L['bandana']['ind'] = nid('bandana')

    for side, key in ((-1, 'armL'), (1, 'armR')):
        ar = (arms or {}).get(side, {})
        sx = SHOULDER[0] * side
        L[key] = layer("Arm", arm_shapes(), p=(sx, SHOULDER[1]), a=(0, 0),
                       r=ar.get('r', rest(side)), parent=ids['body'])
        L[key]['ind'] = nid(key)

    for side, key in ((-1, 'footL'), (1, 'footR')):
        ft = (feet or {}).get(side, {})
        L[key] = layer("Foot", foot_shapes(), p=ft.get('p', (19 * side, -7)),
                       r=ft.get('r', 0), parent=ids['root'])
        L[key]['ind'] = nid(key)

    prop_layers = []
    for pl in props:
        pl['ind'] = next(ind)
        prop_layers.append(pl)
    behind = []
    for pl in back_props:  # drawn behind the character
        pl['ind'] = next(ind)
        behind.append(pl)

    front = [L[k] for side, k in ((-1, 'armL'), (1, 'armR'))
             if side in (arm_front or ())]
    order = prop_layers + front + [L['eyes']] + (
        [L['happy']] if 'happy' in L else []) + [
        L['head'], L['earL'], L['earR'], L['bandana']] + [
        x for x in (L['armL'], L['armR']) if x not in front] + [
        L['footL'], L['footR'], L['body'], L['tail'], L['root']] + behind
    for lay in order:
        lay['ip'] = 0
        lay['op'] = op
    return {"v": "5.7.4", "fr": FPS, "ip": 0, "op": op, "w": 200, "h": 200,
            "nm": name, "ddd": 0, "assets": [], "layers": order}


def blink(at, base=100):
    """Eye scale keyframes with a blink starting at each frame in `at`."""
    kfs = [(0, [100, base])]
    for f in at:
        kfs += [(f, [100, base], 'in'), (f + 3, [100, 8], 'out'),
                (f + 6, [100, base])]
    return kfs


def loop(frames, values, ease='io'):
    return [(f, v, ease) for f, v in zip(frames, values)]


# ── Animations ────────────────────────────────────────────────────────────────
def anim_idle():
    op = 120  # 4 s loop: breathe, glance, blink, ear twitch
    return build(
        "Quokka Idle", op,
        root={'s': loop([0, 30, 60, 90, 120],
                        [[100, 100], [102, 97.5], [100, 100], [102, 97.5],
                         [100, 100]])},
        head={'r': loop([0, 40, 60, 100, 120], [0, -4, -4, 3, 0])},
        eyes={'s': blink([24, 84]),
              'p': loop([0, 40, 60, 70, 100, 120],
                        [[0, EYE_Y], [-2.5, EYE_Y], [-2.5, EYE_Y],
                         [2, EYE_Y], [2, EYE_Y], [0, EYE_Y]])},
        ears={1: {'r': loop([0, 50, 54, 58, 62, 120], [0, 0, 14, -4, 0, 0])}},
        tail={'r': loop([0, 60, 120], [0, -10, 0])},
    )


def anim_wave():
    op = 60
    up = -132
    wave = [(0, rest(1), 'back'), (10, up)]
    for i, f in enumerate(range(16, 46, 6)):
        wave.append((f, up + (22 if i % 2 == 0 else 0)))
    wave += [(48, up, 'io'), (58, rest(1)), (60, rest(1))]
    return build(
        "Quokka Wave", op,
        root={'s': [(0, [100, 100], 'io'), (6, [104, 95], 'back'),
                    (14, [100, 100]), (60, [100, 100])]},
        head={'r': [(0, 0), (12, 7), (46, 7), (58, 0), (60, 0)]},
        eyes={'s': blink([30])},
        ears={-1: {'r': [(0, 0), (12, -10, 'back'), (20, 0), (60, 0)]},
              1: {'r': [(0, 0), (12, 10, 'back'), (20, 0), (60, 0)]}},
        arms={1: {'r': wave}},
        arm_front=(1,),
        tail={'r': loop([0, 15, 30, 45, 60], [0, -12, 0, -12, 0])},
    )


def anim_point():
    op = 60  # points right, toward the next Journey node
    out = -104
    return build(
        "Quokka Point", op,
        root={'s': [(0, [100, 100]), (6, [103, 96], 'back'), (14, [100, 100]),
                    (60, [100, 100])],
              'r': [(0, 0), (10, 4), (48, 4), (58, 0), (60, 0)]},
        head={'r': [(0, 0), (10, 9), (48, 9), (58, 0), (60, 0)]},
        eyes={'p': [(0, [0, EYE_Y]), (8, [4, EYE_Y - 1]), (48, [4, EYE_Y - 1]),
                    (58, [0, EYE_Y]), (60, [0, EYE_Y])],
              's': blink([34])},
        arms={1: {'r': [(0, rest(1), 'back'), (10, out), (18, out + 8),
                        (24, out), (30, out + 8), (36, out), (50, out),
                        (58, rest(1)), (60, rest(1))]}},
        props=[sparkle_layer("Spark", 182, 108, 8, C['gold'], 14),
               sparkle_layer("Spark", 188, 132, 5, C['orange'], 22)],
    )


def anim_celebrate():
    op = 60
    jump = [(0, [100, 186], 'out'), (6, [100, 190], 'out'),
            (16, [100, 170], 'in'), (26, [100, 186], 'out'),
            (30, [100, 188], 'out'), (38, [100, 178], 'in'),
            (46, [100, 186], 'io'), (60, [100, 186])]
    squash = [(0, [88, 88]), (6, [97, 80], 'out'), (12, [84, 94]),
              (24, [88, 88]), (27, [97, 81], 'out'), (32, [86, 92]),
              (44, [88, 88]), (47, [93, 83], 'out'), (54, [88, 88]),
              (60, [88, 88])]
    arms_up = lambda side: [(0, rest(side), 'back'), (8, -128 * side),
                            (16, -142 * side), (24, -128 * side),
                            (36, -142 * side), (48, -128 * side, 'io'),
                            (58, rest(side)), (60, rest(side))]
    cols = [C['gold'], C['teal'], C['pink'], C['orange'], C['navyLight']]
    confetti = []
    bursts = [(-62, -58), (60, -64), (-40, -86), (44, -84), (-74, -20),
              (76, -26), (-16, -92), (20, -96)]
    for i, (dx, dy) in enumerate(bursts):
        confetti.append(confetti_layer(
            "Confetti", 100, 88, dx * 1.2, dy + 20, cols[i % len(cols)], 12 + i % 3,
            shape='rc' if i % 2 == 0 else 'el', rot=300 if i % 2 else -320))
    return build(
        "Quokka Celebrate", op,
        root={'p': jump, 's': squash},
        root_scale=88, arm_front=(-1, 1),
        head={'r': [(0, 0), (16, -5), (30, 5), (44, -3), (56, 0), (60, 0)]},
        arms={-1: {'r': arms_up(-1)}, 1: {'r': arms_up(1)}},
        ears={-1: {'r': [(0, 0), (16, -14), (26, 6), (36, -10), (48, 0),
                         (60, 0)]},
              1: {'r': [(0, 0), (16, 14), (26, -6), (36, 10), (48, 0),
                        (60, 0)]}},
        happy_eyes=[(0, 0), (12, 100), (50, 0)],
        feet={-1: {'r': [(0, 0), (16, -18), (26, 0), (38, -12), (46, 0),
                         (60, 0)]},
              1: {'r': [(0, 0), (16, 18), (26, 0), (38, 12), (46, 0),
                        (60, 0)]}},
        tail={'r': [(0, 0), (16, -20), (30, 4), (40, -14), (52, 0), (60, 0)]},
        back_props=confetti,
        props=[
            sparkle_layer("Spark", 34, 40, 9, C['gold'], 10),
            sparkle_layer("Spark", 170, 34, 7, C['gold'], 16),
            sparkle_layer("Spark", 176, 92, 6, C['teal'], 24),
            sparkle_layer("Spark", 24, 98, 6, C['pink'], 30),
        ],
    )


def anim_dance():
    op = 60
    sway = loop([0, 15, 30, 45, 60], [0, 8, 0, -8, 0])
    bob = loop([0, 7.5, 15, 22.5, 30, 37.5, 45, 52.5, 60],
               [[100, 186], [100, 180], [100, 186], [100, 180], [100, 186],
                [100, 180], [100, 186], [100, 180], [100, 186]])
    return build(
        "Quokka Dance", op,
        root={'r': sway, 'p': bob},
        head={'r': loop([0, 15, 30, 45, 60], [0, -10, 0, 10, 0])},
        arms={-1: {'r': loop([0, 15, 30, 45, 60], [120, 150, 120, 40, 120])},
              1: {'r': loop([0, 15, 30, 45, 60], [-40, -120, -150, -120, -40])}},
        eyes={'s': blink([40])},
        feet={-1: {'p': loop([0, 15, 30, 60], [[-19, -7], [-19, -14],
                                                [-19, -7], [-19, -7]])},
              1: {'p': loop([0, 30, 45, 60], [[19, -7], [19, -7], [19, -14],
                                               [19, -7]])}},
        tail={'r': loop([0, 15, 30, 45, 60], [0, 14, 0, -14, 0])},
        props=[note_layer("Note", 30, 84, C['navyLight'], 0),
               note_layer("Note", 172, 76, C['orange'], 18, drift=-8),
               note_layer("Note", 36, 112, C['teal'], 30, dur=28)],
    )


def anim_walk():
    op = 30  # in-place walk cycle
    return build(
        "Quokka Walk", op,
        root={'p': loop([0, 7.5, 15, 22.5, 30],
                        [[100, 186], [100, 181], [100, 186], [100, 181],
                         [100, 186]]),
              'r': loop([0, 15, 30], [-3, 3, -3])},
        head={'r': loop([0, 15, 30], [3, -3, 3])},
        arms={-1: {'r': loop([0, 15, 30], [-10, -55, -10])},
              1: {'r': loop([0, 15, 30], [55, 10, 55])}},
        feet={-1: {'p': loop([0, 7.5, 15, 30], [[-19, -7], [-17, -15],
                                                 [-19, -7], [-19, -7]]),
                   'r': loop([0, 7.5, 15, 30], [0, -14, 0, 0])},
              1: {'p': loop([0, 15, 22.5, 30], [[19, -7], [19, -7],
                                                 [17, -15], [19, -7]]),
                  'r': loop([0, 15, 22.5, 30], [0, 0, 14, 0])}},
        tail={'r': loop([0, 15, 30], [-8, 8, -8])},
    )


def anim_think():
    op = 90
    dots = []
    for i, x in enumerate((166, 177, 188)):
        f = 10 + i * 8
        dots.append(layer("Dot", [gr([el(0, 0, 6, 6), fl(C['bubbleLine'])],
                                     "dot")],
                          p=(x, 34),
                          s=[(0, [0, 0], 'hold'), (f, [0, 0], 'back'),
                             (f + 8, [100, 100], 'hold'), (70, [100, 100]),
                             (78, [0, 0]), (90, [0, 0])]))
    bubble = layer("Bubble", [
        gr([el(162, 64, 6, 6), fl(C['bubble']), st(C['bubbleLine'], 2)], "b3"),
        gr([el(170, 52, 10, 9), fl(C['bubble']), st(C['bubbleLine'], 2)], "b2"),
        gr([rc(177, 34, 40, 26, 13), fl(C['bubble']), st(C['bubbleLine'], 2)],
           "b1")],
        s=[(0, [0, 0], 'back'), (8, [100, 100], 'hold'), (80, [100, 100], 'in'),
           (88, [0, 0]), (90, [0, 0])],
        a=(166, 60), p=(166, 60))
    return build(
        "Quokka Think", op,
        root_xy=(92, 188), root_scale=90,
        mouth='smile',
        head={'r': loop([0, 20, 70, 90], [0, -9, -9, 0])},
        eyes={'p': loop([0, 20, 70, 90], [[0, EYE_Y], [3, EYE_Y - 4],
                                          [3, EYE_Y - 4], [0, EYE_Y]]),
              's': blink([48])},
        arms={1: {'r': loop([0, 14, 76, 90], [rest(1), 104, 104, rest(1)])}},
        arm_front=(1,),
        tail={'r': loop([0, 45, 90], [0, -10, 0])},
        props=dots + [bubble],
    )


ANIMS = {
    'idle': anim_idle, 'wave': anim_wave, 'point': anim_point,
    'celebrate': anim_celebrate, 'dance': anim_dance, 'walk': anim_walk,
    'think': anim_think,
}

if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for key, fn in ANIMS.items():
        path = os.path.join(OUT, f'quokka_{key}.json')
        with open(path, 'w') as f:
            json.dump(fn(), f, separators=(',', ':'))
        print(f'wrote {os.path.relpath(path)} ({os.path.getsize(path)} B)')
