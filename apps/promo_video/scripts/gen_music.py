#!/usr/bin/env python3
"""Instrumental bed via Lyria on Vertex AI (roavvy-dev). Writes assets/audio/music_<n>.wav (~30s each)."""
import base64, json, pathlib, subprocess, urllib.request
ROOT = pathlib.Path(__file__).resolve().parent.parent
PROMPT = ("Uplifting, warm indie-pop travel montage instrumental, 110 BPM, bright acoustic guitar strums, "
          "light claps, soft synth pads and a gentle building beat, optimistic and adventurous, "
          "clean mix suitable under a voiceover.")
NEG = "vocals, singing, lyrics, harsh distortion"
tok = subprocess.check_output(["gcloud", "auth", "print-access-token"], text=True).strip()
url = ("https://us-central1-aiplatform.googleapis.com/v1/projects/roavvy-dev/locations/us-central1/"
       "publishers/google/models/lyria-002:predict")
body = {"instances": [{"prompt": PROMPT, "negative_prompt": NEG, "sample_count": 2}], "parameters": {}}
req = urllib.request.Request(url, json.dumps(body).encode(),
    {"Authorization": f"Bearer {tok}", "Content-Type": "application/json"})
with urllib.request.urlopen(req) as r:
    preds = json.load(r)["predictions"]
for i, p in enumerate(preds, 1):
    b = p.get("bytesBase64Encoded") or p.get("audioContent")
    (ROOT / f"assets/audio/music_{i}.wav").write_bytes(base64.b64decode(b))
    print("saved", f"music_{i}.wav")
