#!/usr/bin/env python3
"""Voiceover lines -> assets/audio/<id>.wav via Cloud Text-to-Speech (roavvy-dev)."""
import base64, json, pathlib, subprocess, sys, urllib.request
ROOT = pathlib.Path(__file__).resolve().parent.parent
cfg = json.loads((ROOT / "scripts/voiceover.json").read_text())
tok = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
out = {}
for line in cfg["lines"]:
    if sys.argv[1:] and line["id"] not in sys.argv[1:]: continue
    body = {"input": {"text": line["text"]},
            "voice": {"languageCode": cfg["lang"], "name": cfg["voice"]},
            "audioConfig": {"audioEncoding": "LINEAR16", "sampleRateHertz": 48000}}
    req = urllib.request.Request("https://texttospeech.googleapis.com/v1/text:synthesize",
        json.dumps(body).encode(), {"Authorization": f"Bearer {tok}",
        "x-goog-user-project": "roavvy-dev", "Content-Type": "application/json"})
    with urllib.request.urlopen(req) as r:
        p = ROOT / f"assets/audio/{line['id']}.wav"
        p.write_bytes(base64.b64decode(json.load(r)["audioContent"]))
        print("saved", p.name)
