#!/usr/bin/env python3
"""Split line-art symbols into a MASK and a DETAIL layer (M311, ADR-194).

  python3 -I tools/symbol_lineart/process.py [--only US,FR]

For each raw/<CC>/<slug>.png:
  * black lines = pixels darker than mid grey
  * drop specks, frames (a thin component spanning most of the image or
    touching its edge) and flat ground lines
  * MASK   = everything inside the outer contour (small gaps closed, thin
             spurs such as a ground line opened away)
  * DETAIL = the lines inside the mask
Both are cropped to the same box, traced with potrace, and written to
assets/svg/<CC>/<slug>.svg (mask) and <slug>.detail.svg. A preview PNG
(mask in grey, lines in black) goes to assets/preview/, and report.json
records each symbol's checks.
"""
import argparse, json, pathlib, subprocess, sys, tempfile

import numpy as np
from PIL import Image
from scipy import ndimage as ndi

HERE = pathlib.Path(__file__).resolve().parent
SIZE = 1024


def disk(r: int) -> np.ndarray:
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r


def clean_lines(lines: np.ndarray) -> tuple[np.ndarray, list[str]]:
    """Remove specks, frames and ground lines. Returns kept lines + notes."""
    h, w = lines.shape
    lab, n = ndi.label(lines, structure=np.ones((3, 3)))
    if n == 0:
        return lines, ["no lines"]
    sizes = ndi.sum(lines, lab, range(1, n + 1))
    boxes = ndi.find_objects(lab)
    keep = np.zeros(n + 1, bool)
    notes = []
    for i, (sl, size) in enumerate(zip(boxes, sizes), start=1):
        ys, xs = sl
        bh, bw = ys.stop - ys.start, xs.stop - xs.start
        fill = size / max(1, bh * bw)
        touches = ys.start <= 2 or xs.start <= 2 or ys.stop >= h - 2 or xs.stop >= w - 2
        if size < 40:
            continue  # speck
        if bw > 0.8 * w and bh > 0.8 * h and fill < 0.2:
            notes.append("frame removed")
            continue
        if touches and fill < 0.2 and (bw > 0.6 * w or bh > 0.6 * h):
            notes.append("edge frame removed")
            continue
        if bh < 0.025 * h and bw > 0.35 * w and ys.start > 0.6 * h:
            notes.append("ground line removed")
            continue
        keep[i] = True
    return keep[lab], notes


def split(img: Image.Image) -> tuple[np.ndarray, np.ndarray, list[str]]:
    g = np.asarray(img.convert("L").resize((SIZE, SIZE), Image.LANCZOS), dtype=np.uint8)
    lines = g < 128
    lines, notes = clean_lines(lines)

    # Seal small gaps in the outer contour, then everything the outside
    # can't reach is the shape.
    sealed = ndi.binary_closing(lines, structure=disk(4), iterations=1)
    sealed = ndi.binary_dilation(sealed, structure=disk(2))
    outside_seed = np.zeros_like(sealed)
    outside_seed[0, :] = outside_seed[-1, :] = True
    outside_seed[:, 0] = outside_seed[:, -1] = True
    outside = ndi.binary_propagation(outside_seed & ~sealed, mask=~sealed)
    mask = ~outside
    mask = ndi.binary_erosion(mask, structure=disk(2))
    # Thin spurs (a ground line, a stray stroke) are not shape.
    mask = ndi.binary_opening(mask, structure=disk(3))
    # Keep the main body and any sizeable separate parts.
    lab, n = ndi.label(mask)
    if n > 1:
        sizes = ndi.sum(mask, lab, range(1, n + 1))
        big = sizes.max()
        keep = np.zeros(n + 1, bool)
        keep[1:] = sizes >= 0.04 * big
        mask = keep[lab]
    detail = lines & ndi.binary_dilation(mask, structure=disk(2))
    return mask, detail, notes


def potrace(bits: np.ndarray, out: pathlib.Path, turd: int) -> None:
    with tempfile.TemporaryDirectory() as td:
        pbm = pathlib.Path(td) / "in.pbm"
        Image.fromarray((~bits).astype(np.uint8) * 255).convert("1").save(pbm)
        subprocess.run(["potrace", "-s", "-t", str(turd), "-O", "0.4", "-o", str(out), str(pbm)],
                       check=True)


def process(raw: pathlib.Path, cc: str) -> dict:
    slug = raw.stem
    mask, detail, notes = split(Image.open(raw))
    h, w = mask.shape
    cover = float(mask.mean())
    ys, xs = np.nonzero(mask)
    report = {"slug": slug, "country": cc, "coverage": round(cover, 3), "notes": notes}
    problems = []
    if len(ys) == 0:
        problems.append("empty mask")
    else:
        if cover < 0.08:
            problems.append(f"mask too small ({cover:.0%})")
        if cover > 0.85:
            problems.append(f"mask too big ({cover:.0%}) - frame not removed?")
        if ys.min() <= 1 or xs.min() <= 1 or ys.max() >= h - 2 or xs.max() >= w - 2:
            problems.append("mask touches the edge")
    report["problems"] = problems
    if problems:
        return report

    # Crop both layers to the shape plus a small margin, square-padded so
    # the symbol keeps its proportions.
    pad = 12
    y0, y1 = max(0, ys.min() - pad), min(h, ys.max() + pad + 1)
    x0, x1 = max(0, xs.min() - pad), min(w, xs.max() + pad + 1)
    mask_c, detail_c = mask[y0:y1, x0:x1], detail[y0:y1, x0:x1]
    report["box"] = [int(x1 - x0), int(y1 - y0)]

    out_dir = HERE / "assets" / "svg" / cc
    out_dir.mkdir(parents=True, exist_ok=True)
    potrace(mask_c, out_dir / f"{slug}.svg", turd=40)
    potrace(detail_c, out_dir / f"{slug}.detail.svg", turd=6)

    prev = np.full(mask_c.shape + (3,), 255, np.uint8)
    prev[mask_c] = (205, 210, 220)
    prev[detail_c] = (20, 24, 32)
    pdir = HERE / "assets" / "preview"
    pdir.mkdir(parents=True, exist_ok=True)
    Image.fromarray(prev).save(pdir / f"{slug}.png")
    return report


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    a = ap.parse_args()
    only = {c.strip().upper() for c in a.only.split(",") if c.strip()}
    reports = []
    for raw in sorted((HERE / "raw").glob("*/*.png")):
        cc = raw.parent.name
        if only and cc not in only:
            continue
        r = process(raw, cc)
        reports.append(r)
        status = "FAIL " + "; ".join(r["problems"]) if r["problems"] else "ok"
        print(f"{cc} {r['slug']}: {status} cover={r['coverage']} {' '.join(r['notes'])}")
    (HERE / "assets").mkdir(exist_ok=True)
    (HERE / "assets" / "report.json").write_text(json.dumps(reports, indent=1))
    return 1 if any(r["problems"] for r in reports) else 0


if __name__ == "__main__":
    sys.exit(main())
