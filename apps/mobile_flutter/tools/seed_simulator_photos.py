#!/usr/bin/env python3
"""Seed an iOS Simulator's photo library with GPS- and date-tagged photos.

Copies a sample of real photos (default: previews from the Mac's Photos
library), strips ALL their original metadata, stamps each with a test
location and capture date from ITINERARY, and adds them to a simulator
with `xcrun simctl addmedia`.

The output folder is outside the repo on purpose: the pictures are personal
and must never be committed.

    python3 tools/seed_simulator_photos.py                    # build + add to booted sim
    python3 tools/seed_simulator_photos.py --udid <UDID>      # pick a simulator (boots it)
    python3 tools/seed_simulator_photos.py --no-add           # only write the files
    python3 tools/seed_simulator_photos.py --source ~/some/dir

To start clean, erase the simulator first (Device > Erase All Content and
Settings, or `xcrun simctl erase <UDID>` while it is shut down).
"""

import argparse
import datetime as dt
import os
import random
import shutil
import subprocess
import sys

from PIL import Image

DEFAULT_SOURCE = os.path.expanduser(
    "~/Pictures/Photos Library.photoslibrary/resources/derivatives")
DEFAULT_OUT = os.path.expanduser("~/roavvy-sim-photos")

# (country, lat, lng, first day, last day, photos)
# Trips are chosen to exercise the tee screens:
#  - ZA -> MZ -> ZA in 2019 gives 3 trips = 6 passport stamps (M261).
#  - ZA -> MZ again in 2023, so a year range changes the stamps (M255/M260).
#  - Trips spread over 2018-2025 for the year slider, and groups of
#    neighbours for multi-country designs.
ITINERARY = [
    ("KE", -1.2864, 36.8172, "2018-08-02", "2018-08-07", 3),   # Nairobi
    ("TZ", -3.3869, 36.6830, "2018-08-08", "2018-08-13", 3),   # Arusha
    ("ZA", -33.9249, 18.4241, "2019-03-01", "2019-03-09", 4),  # Cape Town
    ("MZ", -25.9692, 32.5732, "2019-03-10", "2019-03-15", 3),  # Maputo
    ("ZA", -26.2041, 28.0473, "2019-03-16", "2019-03-20", 3),  # Johannesburg
    ("GB", 51.5072, -0.1276, "2021-05-01", "2021-05-04", 3),   # London
    ("FR", 48.8566, 2.3522, "2021-05-05", "2021-05-08", 3),    # Paris
    ("IT", 41.9028, 12.4964, "2021-05-09", "2021-05-12", 3),   # Rome
    ("ES", 41.3874, 2.1686, "2021-05-13", "2021-05-16", 3),    # Barcelona
    ("JP", 35.6762, 139.6503, "2022-10-01", "2022-10-07", 3),  # Tokyo
    ("TH", 13.7563, 100.5018, "2022-10-08", "2022-10-12", 3),  # Bangkok
    ("ZA", -33.9249, 18.4241, "2023-06-01", "2023-06-08", 3),  # Cape Town
    ("MZ", -25.9692, 32.5732, "2023-06-09", "2023-06-14", 3),  # Maputo
    ("US", 40.7128, -74.0060, "2024-04-01", "2024-04-05", 3),  # New York
    ("CA", 43.6532, -79.3832, "2024-04-06", "2024-04-09", 3),  # Toronto
    ("MX", 19.4326, -99.1332, "2024-04-10", "2024-04-14", 3),  # Mexico City
    ("AU", -33.8688, 151.2093, "2025-01-05", "2025-01-12", 3), # Sydney
    ("NZ", -36.8485, 174.7633, "2025-01-13", "2025-01-18", 3), # Auckland
]


def dms(value):
    value = abs(value)
    d = int(value)
    m = int((value - d) * 60)
    s = round((value - d - m / 60) * 3600, 2)
    return (float(d), float(m), float(s))


def find_sources(root, count, seed):
    found = []
    for dirpath, _, files in os.walk(root):
        for f in files:
            if f.lower().endswith((".jpg", ".jpeg", ".heic", ".png")):
                p = os.path.join(dirpath, f)
                try:
                    if os.path.getsize(p) > 150_000:
                        found.append(p)
                except OSError:
                    pass
    if len(found) < count:
        sys.exit(f"Only {len(found)} usable photos in {root}; need {count}.")
    random.Random(seed).shuffle(found)
    return found[:count]


def stamp(src, dst, lat, lng, when):
    img = Image.open(src)
    img = img.convert("RGB")
    img.thumbnail((1600, 1600))
    exif = Image.Exif()          # fresh: none of the original metadata
    stamp_text = when.strftime("%Y:%m:%d %H:%M:%S")
    exif[0x0132] = stamp_text    # DateTime
    exif[0x8769] = {             # Exif IFD
        0x9003: stamp_text,      # DateTimeOriginal
        0x9004: stamp_text,      # DateTimeDigitized
    }
    exif[0x8825] = {             # GPS IFD
        0: b"\x02\x03\x00\x00",
        1: "N" if lat >= 0 else "S",
        2: dms(lat),
        3: "E" if lng >= 0 else "W",
        4: dms(lng),
    }
    img.save(dst, "JPEG", quality=85, exif=exif)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--source", default=DEFAULT_SOURCE)
    ap.add_argument("--out", default=DEFAULT_OUT)
    ap.add_argument("--udid", default="booted")
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--no-add", action="store_true")
    args = ap.parse_args()

    total = sum(row[5] for row in ITINERARY)
    sources = find_sources(args.source, total, args.seed)

    shutil.rmtree(args.out, ignore_errors=True)
    os.makedirs(args.out)
    rnd = random.Random(args.seed)
    written = []
    i = 0
    for cc, lat, lng, first, last, n in ITINERARY:
        d0 = dt.date.fromisoformat(first)
        d1 = dt.date.fromisoformat(last)
        span = (d1 - d0).days
        for k in range(n):
            day = d0 + dt.timedelta(days=round(span * k / max(n - 1, 1)))
            when = dt.datetime.combine(day, dt.time(10 + rnd.randint(0, 7), rnd.randint(0, 59)))
            jlat = lat + rnd.uniform(-0.02, 0.02)
            jlng = lng + rnd.uniform(-0.02, 0.02)
            dst = os.path.join(args.out, f"{when:%Y%m%d}_{cc}_{k + 1}.jpg")
            stamp(sources[i], dst, jlat, jlng, when)
            written.append(dst)
            i += 1
    print(f"Wrote {len(written)} photos to {args.out}")

    if args.no_add:
        return
    if args.udid != "booted":
        subprocess.run(["xcrun", "simctl", "boot", args.udid], stderr=subprocess.DEVNULL)
        subprocess.run(["xcrun", "simctl", "bootstatus", args.udid, "-b"], check=True,
                       stdout=subprocess.DEVNULL)
    subprocess.run(["xcrun", "simctl", "addmedia", args.udid, *sorted(written)], check=True)
    print(f"Added {len(written)} photos to simulator {args.udid}")


if __name__ == "__main__":
    main()
