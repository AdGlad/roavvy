#!/usr/bin/env python3
"""Generate the Roavvy Dev app icon set (M228, ADR-187).

Reads ios/Runner/Assets.xcassets/AppIcon.appiconset (the live app's icons,
never modified) and writes AppIcon-dev.appiconset next to it: every image gets
an orange "DEV" band across the bottom so the dev app is unmistakable on the
home screen.

    python3 tool/make_dev_icon.py        # from apps/mobile_flutter
"""
import json
import pathlib
import shutil

from PIL import Image, ImageDraw, ImageFont

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
DST = ROOT / "ios/Runner/Assets.xcassets/AppIcon-dev.appiconset"
BAND = (255, 122, 0)  # orange
TEXT = (255, 255, 255)
FONTS = [
    "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
    "/System/Library/Fonts/Helvetica.ttc",
]


def font(size: int) -> ImageFont.ImageFont:
    for path in FONTS:
        try:
            return ImageFont.truetype(path, size)
        except OSError:
            continue
    return ImageFont.load_default()


def badge(img: Image.Image) -> Image.Image:
    has_alpha = img.mode == "RGBA"
    out = img.convert("RGBA")
    w, h = out.size
    band_h = max(3, round(h * 0.28))
    draw = ImageDraw.Draw(out)
    draw.rectangle([0, h - band_h, w, h], fill=BAND)
    if h >= 29:  # text is unreadable on the tiniest sizes; band alone signals
        f = font(round(band_h * 0.72))
        box = draw.textbbox((0, 0), "DEV", font=f)
        tw, th = box[2] - box[0], box[3] - box[1]
        x = (w - tw) / 2 - box[0]
        y = h - band_h + (band_h - th) / 2 - box[1]
        draw.text((x, y), "DEV", font=f, fill=TEXT)
    # App Store / marketing icons must stay opaque, like the originals.
    return out if has_alpha else out.convert("RGB")


def main() -> None:
    DST.mkdir(exist_ok=True)
    contents = json.loads((SRC / "Contents.json").read_text())
    for name in {i["filename"] for i in contents["images"] if "filename" in i}:
        with Image.open(SRC / name) as img:
            badge(img).save(DST / name)
    shutil.copy(SRC / "Contents.json", DST / "Contents.json")
    print(f"wrote {DST}")


if __name__ == "__main__":
    main()
