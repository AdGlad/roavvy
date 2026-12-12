#!/usr/bin/env python3
"""Generate travel b-roll with Veo on Vertex AI (roavvy-dev only).

Usage: python3 gen_broll.py [--model veo-3.1-lite-generate-001] [--samples 2] [ids...]
Writes assets/broll/<id>_<n>.mp4. Skips ids whose files already exist.
"""
import argparse, base64, json, pathlib, subprocess, sys, time, urllib.request

PROJECT = "roavvy-dev"  # never prod
LOC = "us-central1"
ROOT = pathlib.Path(__file__).resolve().parent.parent

def token():
    return subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()

def post(url, body):
    req = urllib.request.Request(url, json.dumps(body).encode(), {
        "Authorization": f"Bearer {token()}", "Content-Type": "application/json"})
    with urllib.request.urlopen(req) as r:
        return json.load(r)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--model", default="veo-3.1-lite-generate-001")
    ap.add_argument("--samples", type=int, default=2)
    ap.add_argument("--force", action="store_true")
    ap.add_argument("ids", nargs="*")
    a = ap.parse_args()
    cfg = json.loads((ROOT / "scripts/broll_prompts.json").read_text())
    base = f"https://{LOC}-aiplatform.googleapis.com/v1/projects/{PROJECT}/locations/{LOC}/publishers/google/models/{a.model}"
    out = ROOT / "assets/broll"
    ops = {}
    for c in cfg["clips"]:
        if a.ids and c["id"] not in a.ids: continue
        if not a.force and (out / f"{c['id']}_1.mp4").exists(): continue
        body = {"instances": [{"prompt": f"{c['prompt']} {cfg['style']}"}],
                "parameters": {"aspectRatio": "9:16", "durationSeconds": 8, "sampleCount": a.samples,
                               "generateAudio": False, "resolution": "1080p", "personGeneration": "allow_adult"}}
        ops[c["id"]] = post(f"{base}:predictLongRunning", body)["name"]
        print("started", c["id"], flush=True)
    while ops:
        time.sleep(15)
        for cid, name in list(ops.items()):
            r = post(f"{base}:fetchPredictOperation", {"operationName": name})
            if not r.get("done"): continue
            del ops[cid]
            if "error" in r: print("ERROR", cid, r["error"], file=sys.stderr); continue
            vids = r.get("response", {}).get("videos", [])
            if not vids: print("NO VIDEO (filtered?)", cid, json.dumps(r.get("response"))[:300], file=sys.stderr)
            for i, v in enumerate(vids, 1):
                (out / f"{cid}_{i}.mp4").write_bytes(base64.b64decode(v["bytesBase64Encoded"]))
                print("saved", f"{cid}_{i}.mp4", flush=True)

if __name__ == "__main__":
    main()
