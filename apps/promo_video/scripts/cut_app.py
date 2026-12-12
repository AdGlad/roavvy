#!/usr/bin/env python3
"""Cut assets/app/raw*.mp4 into the edit's app clips using marks*.json.

Each clip: (output, recording, mark, offset seconds after the mark, length).
Lengths include the crossfade tail (timeline FADE) plus a little slack.
"""
import json, pathlib, subprocess

ROOT = pathlib.Path(__file__).resolve().parent.parent / "assets/app"

CLIPS = [
    ("app_intro.mp4", "raw", "onboarding", 0.2, 5.0),   # "Your travels, discovered"
    ("app_scan.mp4", "raw", "scan", 4.8, 6.8),          # USA lights up, Iceland, US→Kenya
    ("app_map.mp4", "raw", "scan", 13.1, 6.0),          # Kenya → Tanzania → South Africa
    ("app_summary.mp4", "raw", "summary", 1.6, 4.4),    # "16 countries in your camera roll"
    ("app_journey.mp4", "raw", "tab_Journey", 2.6, 3.8),
    ("app_stats.mp4", "raw", "tab_Stats", 0.2, 3.8),
    ("app_tee.mp4", "raw", "tab_Tees", 1.6, 6.0),
]


def main():
    for out, rec, mark, off, length in CLIPS:
        marks_file = ROOT / f"marks{rec[3:]}.json"
        if not marks_file.exists():
            print("skip", out, "(no", marks_file.name + ")")
            continue
        marks = json.loads(marks_file.read_text())
        if mark not in marks:
            print("skip", out, "(no mark", mark + ")")
            continue
        start = marks[mark] + off
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", f"{start:.2f}", "-i", str(ROOT / f"{rec}.mp4"),
                        "-t", f"{length:.2f}", "-an", "-c:v", "libx264", "-crf", "16", "-preset", "medium",
                        "-pix_fmt", "yuv420p", "-r", "30", str(ROOT / out)], check=True)
        print(f"cut {out}: {start:.2f}s +{length}s")


if __name__ == "__main__":
    main()
