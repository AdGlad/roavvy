#!/usr/bin/env python3
"""Generate black line-art symbols with Vertex gemini-2.5-flash-image (M311, ADR-194).

  python3 -I tools/symbol_lineart/generate.py [--project roavvy-prod] [--only US,FR] [--reroll slug,...]

Writes raw/<CC>/<slug>.png next to this script. Existing files are kept unless
re-rolled. Needs `gcloud auth` (ADC token); about US$0.04 per image.
"""
import argparse, base64, json, pathlib, subprocess, sys, time, urllib.error, urllib.request
from concurrent.futures import ThreadPoolExecutor

HERE = pathlib.Path(__file__).resolve().parent
MODEL = "gemini-2.5-flash-image"
PROMPT = (
    "Clean black ink line art of {subject}. One bold, closed outer contour line around the whole "
    "subject, and fine interior detail lines inside it ({detail}). Tattoo stencil / colouring-book page style. Pure black lines on a pure white background; "
    "the inside of the shape stays white. No solid black areas, no fill, no shading, no gradients, no "
    "text, no lettering, no frame, no border, no circle around it, no ground line, no shadow, no scenery. "
    "The subject stands alone: no background scene, no landscape, no sky, no other objects. "
    "The whole subject fully visible, centred, with a wide white margin. Square image."
)
DETAIL = {
    "animal": "natural anatomy only: feathers, fur direction, muscles, eye, beak or mouth; no patterns, no ornaments",
    "landmark": "architecture: windows, arches drawn as outlines, bricks, girders, columns, roof lines",
    "plant": "petals, leaf veins, stems",
    "nature": "natural forms only: snow-cap edge, ridges, rock and slope lines; no buildings, no people",
}


def generate(project: str, subject: str, kind: str, out: pathlib.Path) -> str:
    token = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
    body = {
        "contents": [{"role": "user", "parts": [{"text": PROMPT.format(subject=subject, detail=DETAIL.get(kind, DETAIL["landmark"]))}]}],
        "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": "1:1"}},
    }
    url = (f"https://us-central1-aiplatform.googleapis.com/v1/projects/{project}/locations/"
           f"us-central1/publishers/google/models/{MODEL}:generateContent")
    req = urllib.request.Request(url, data=json.dumps(body).encode(), headers={
        "Authorization": f"Bearer {token}", "x-goog-user-project": project,
        "Content-Type": "application/json"})
    for attempt in range(8):
        try:
            resp = json.load(urllib.request.urlopen(req, timeout=180))
            break
        except urllib.error.HTTPError as e:
            if e.code not in (429, 500, 503) or attempt == 7:
                return f"HTTP {e.code}"
            time.sleep(15 * (attempt + 1))
    for c in resp.get("candidates", []):
        for p in c.get("content", {}).get("parts", []):
            if "inlineData" in p:
                out.parent.mkdir(parents=True, exist_ok=True)
                out.write_bytes(base64.b64decode(p["inlineData"]["data"]))
                return "ok"
    return "no image: " + json.dumps(resp)[:200]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--project", default="roavvy-prod")
    ap.add_argument("--only", default="", help="comma-separated ISO codes")
    ap.add_argument("--reroll", default="", help="comma-separated slugs to regenerate")
    a = ap.parse_args()
    only = {c.strip().upper() for c in a.only.split(",") if c.strip()}
    reroll = {s.strip() for s in a.reroll.split(",") if s.strip()}
    table = json.loads((HERE / "symbols.json").read_text())
    jobs = []
    for cc, syms in table.items():
        if cc.startswith("_") or (only and cc not in only):
            continue
        for s in syms:
            out = HERE / "raw" / cc / f"{s['slug']}.png"
            if out.exists() and s["slug"] not in reroll:
                continue
            jobs.append((s["subject"], s.get("kind", "landmark"), out))
    with ThreadPoolExecutor(1) as pool:
        for (subject, _, out), res in zip(jobs, pool.map(lambda j: generate(a.project, *j), jobs)):
            print(f"{out.relative_to(HERE)}: {res}")
    if not jobs:
        print("nothing to generate")


if __name__ == "__main__":
    sys.exit(main())
