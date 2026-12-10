#!/usr/bin/env python3
"""M263: build a country's missing entry/exit stamp from its own real stamp.

Some countries have real artwork for one direction only. This makes the other
one from it: the direction word is swapped (DEPARTURE -> ARRIVAL) or the
direction arrow is mirrored. Nothing else on the stamp changes.

Only writes new `<base>-derived` files in assets/mobile_png and
assets/mobile_meta; the originals are never modified. Link the results in
assets/mobile_meta/stamp_manifest.json, then run
`dart run tool/generate_studio_v2_passport_stamps.dart`.

Run on macOS (uses its fonts) from apps/mobile_flutter:
    python3 tool/derive_passport_stamps.py
"""
import json
import math

from PIL import Image, ImageChops, ImageDraw, ImageFont

PNG, META = "assets/mobile_png/", "assets/mobile_meta/"
SUP = "/System/Library/Fonts/Supplemental/"
BOLD, REG = SUP + "Arial Bold.ttf", SUP + "Arial.ttf"
NARROW, NARROW_BOLD = SUP + "Arial Narrow.ttf", SUP + "Arial Narrow Bold.ttf"
DIN, SLAB, CJK = SUP + "DIN Alternate Bold.ttf", SUP + "SuperClarendon.ttc", SUP + "Arial Unicode.ttf"
SERIF = SUP + "Times New Roman.ttf"
SOLID = 110  # alpha that counts as ink when separating shapes
SS = 8  # supersampling for drawn text


def erase(box):
    return lambda a: a.paste(0, box)


def text(s, box, font, stretch=True):
    """Draw [s] so its ink fills the height of [box], centred, at most as wide."""
    def run(a):
        x0, y0, x1, y1 = box
        f = ImageFont.truetype(font, (y1 - y0) * SS * 2)
        l, t, r, b = f.getbbox(s)
        im = Image.new("L", (r - l, b - t), 0)
        ImageDraw.Draw(im).text((-l, -t), s, font=f, fill=255)
        im = im.crop(im.getbbox())
        h = y1 - y0
        w = min(x1 - x0, round(im.width * h / im.height))
        im = im.resize((w, h), Image.LANCZOS)
        layer = Image.new("L", a.size, 0)
        layer.paste(im, (round((x0 + x1 - w) / 2), y0))
        a.paste(ImageChops.lighter(a, layer))
    return run


def lift(a, box):
    """Cut out the shapes lying wholly inside [box]; leave any that cross its
    edge (frames, rings). Returns (their alpha, their bounds)."""
    x0, y0, x1, y1 = box
    crop = a.crop(box)
    w, h = crop.size
    px, seen = crop.load(), set()
    cut = Image.new("L", crop.size, 0)
    out = cut.load()
    for sy in range(h):
        for sx in range(w):
            if px[sx, sy] < SOLID or (sx, sy) in seen:
                continue
            stack, shape = [(sx, sy)], []
            seen.add((sx, sy))
            while stack:
                x, y = stack.pop()
                shape.append((x, y))
                for dx in (-1, 0, 1):
                    for dy in (-1, 0, 1):
                        n = (x + dx, y + dy)
                        if 0 <= n[0] < w and 0 <= n[1] < h and n not in seen and px[n] >= SOLID:
                            seen.add(n)
                            stack.append(n)
            if any(x in (0, w - 1) or y in (0, h - 1) for x, y in shape):
                continue
            for x, y in shape:  # with its soft edge
                for nx in range(max(0, x - 2), min(w, x + 3)):
                    for ny in range(max(0, y - 2), min(h, y + 3)):
                        if (nx, ny) == (x, y) or px[nx, ny] < SOLID:
                            out[nx, ny] = px[nx, ny]
    a.paste(ImageChops.subtract(crop, cut), box[:2])
    l, t, r, b = cut.point(lambda v: 255 if v > 90 else 0).getbbox()
    return cut, (x0 + l, y0 + t, x0 + r, y0 + b)


def swap(s, box, font, pad=3, widen=0):
    """Replace the word inside [box] with [s], at the same height and at most
    [widen] px wider on each side."""
    def run(a):
        x0, y0, x1, y1 = box
        _, (l, t, r, b) = lift(a, (x0 - pad, y0 - pad, x1 + pad, y1 + pad))
        text(s, (l - widen, t, r + widen, b), font)(a)
    return run


def mirror(box):
    """Flip the direction arrow inside [box], in place."""
    def run(a):
        cut, (l, t, r, b) = lift(a, box)
        x0, y0 = box[:2]
        arrow = cut.crop((l - x0, 0, r - x0, cut.height)).transpose(Image.FLIP_LEFT_RIGHT)
        layer = Image.new("L", a.size, 0)
        layer.paste(arrow, (l, y0))
        a.paste(ImageChops.lighter(a, layer))
    return run


def arc_text(s, centre, radius, mid_deg, size, font, wipe):
    """Lettering along the lower inside of a round stamp; [wipe] = (r0, r1, a0, a1)."""
    def run(a):
        cx, cy = centre
        r0, r1, a0, a1 = wipe
        for y in range(a.height):
            for x in range(a.width):
                r = math.hypot(x - cx, y - cy)
                d = math.degrees(math.atan2(y - cy, x - cx))
                if r0 <= r <= r1 and a0 <= d <= a1:
                    a.putpixel((x, y), 0)
        f = ImageFont.truetype(font, size * SS)
        widths = [f.getlength(c) / SS for c in s]
        pos = -sum(widths) / 2
        for c, w in zip(s, widths):
            deg = mid_deg - math.degrees((pos + w / 2) / radius)
            g = Image.new("L", (size * SS * 2, size * SS * 2), 0)
            ImageDraw.Draw(g).text((size * SS, size * SS), c, font=f, fill=255, anchor="mm")
            g = g.rotate(90 - deg, resample=Image.BICUBIC).resize((size * 2, size * 2), Image.LANCZOS)
            x = round(cx + radius * math.cos(math.radians(deg)) - size)
            y = round(cy + radius * math.sin(math.radians(deg)) - size)
            layer = Image.new("L", a.size, 0)
            layer.paste(g, (x, y))
            a.paste(ImageChops.lighter(a, layer))
            pos += w
    return run


# output base -> (source base, edits). Boxes are source pixels.
STAMPS = {
    # OR Tambo stamp with the country spelt correctly ("south-africa-za-exit"
    # reads SOUTTH AFRICA).
    "south-africa-za-exit": ("note-41-xx-entry", []),
    "south-africa-za-entry": ("note-41-xx-entry", [swap("ARRIVAL", (141, 75, 253, 91), NARROW_BOLD)]),
    "kuwait-kw-entry": ("kuwait-kw-exit", [
        erase((95, 124, 162, 162)),  # a baked-in "MAY" under the trip date
        arc_text("Arrival", (131, 131), 97, 137, 14, NARROW_BOLD, (85, 106, 112, 163))]),
    "mayotte-yt-entry": ("mayotte-yt-exit", [mirror((32, 141, 86, 196))]),
    "anguilla-ai-exit": ("anguilla-ai-entry", [swap("EXIT SEA/AIR", (93, 150, 252, 167), REG, 2)]),
    "barbados-bb-exit": ("barbados-bb-entry", [swap("EXIT BY AIR", (110, 158, 251, 176), REG, 1)]),
    "gibraltar-gi-exit": ("gibraltar-gi-entry", [swap("DEPARTED", (104, 52, 215, 72), BOLD, 2, widen=8)]),
    "cayman-islands-ky-exit": ("cayman-islands-ky-entry", [swap("DEPARTED", (8, 18, 153, 46), BOLD, 1)]),
    "saint-martin-mf-exit": ("saint-martin-france-xx-entry", [mirror((39, 132, 79, 174))]),
    "marshall-islands-mh-exit": ("marshall-islands-mh-entry", [swap("DEPARTURE", (657, 354, 854, 402), NARROW_BOLD, 12, widen=70)]),
    "macau-mo-exit": ("macau-xx-entry", [
        swap("出", (108, 10, 148, 49), CJK, 1), swap("SAÍDA", (78, 91, 224, 115), BOLD, 1)]),
    "niger-ne-exit": ("niger-ne-entry", [erase((175, 225, 250, 735))] + [
        text(c, (188, 240 + i * 85, 236, 298 + i * 85), BOLD) for i, c in enumerate("SORTIE")]),
    "norway-no-exit": ("norway-no-entry", [mirror((205, 645, 405, 835))]),
    "panama-pa-exit": ("panama-pa-entry", [swap("SALIDA", (460, 480, 936, 586), BOLD)]),
    "british-virgin-islands-vg-exit": ("british-virgin-islands-vg-entry", [swap("EXIT 4", (66, 36, 173, 54), SERIF, 1)]),
    "moldova-md-exit": ("moldova-md-entry", [mirror((14, 150, 74, 200))]),
    "greece-gr-entry": ("greece-gr-exit", [mirror((18, 150, 66, 198))]),
    "slovenia-si-exit": ("slovenia-si-entry", [mirror((13, 154, 80, 216))]),
    "greenland-gl-exit": ("greenland-gl-entry", [mirror((13, 136, 78, 193))]),
    "turkmenistan-tm-entry": ("turkmenistan-tm-exit", [mirror((303, 66, 337, 116))]),
    "samoa-ws-exit": ("samoa-ws-entry", [
        erase((10, 53, 262, 71)), text("Departed FALEOLO Int. Airport", (13, 55, 258, 69), REG),
        erase((10, 130, 266, 172)), text("DEPARTED", (60, 138, 218, 162), BOLD)]),
    "burundi-bi-entry": ("burundi-bi-exit", [swap("ENTREE/12 G", (103, 43, 219, 60), REG, 3, widen=4)]),
    "djibouti-dj-exit": ("djibouti-dj-entry", [swap("SORTIE", (122, 129, 209, 157), BOLD, 0)]),
    "guinea-gn-entry": ("guinea-gn-exit", [swap("ARRIVEE", (76, 135, 281, 157), SLAB, 1)]),
    "new-zealand-nz-exit": ("new-zealand-nz-entry", [swap("NEW ZEALAND EXIT", (31, 12, 313, 40), BOLD, 0)]),
}


def main():
    for base, (src, edits) in STAMPS.items():
        meta = json.load(open(f"{META}{src}.json"))
        img = Image.open(PNG + src + ".png").convert("RGBA")
        alpha = img.getchannel("A").point(lambda v: 0 if v < 40 else v)  # drop scan haze
        for edit in edits:
            edit(alpha)
        # One flat ink colour: the stamp's own, so added lettering matches.
        solid = [p[:3] for p in img.getdata() if p[3] > 200]
        ink = tuple(sorted(c[i] for c in solid)[len(solid) // 2] for i in range(3))
        out = Image.new("RGBA", img.size, ink + (0,))
        out.putalpha(alpha)
        name = base + "-derived"
        out.save(f"{PNG}{name}.png", optimize=True)
        meta["name"], meta["png_asset"] = name, name + ".png"
        with open(f"{META}{name}.json", "w") as f:
            f.write(json.dumps(meta, indent=2, ensure_ascii=False) + "\n")
        print(name, "from", src)


if __name__ == "__main__":
    main()
