# Roavvy promo video

A 44s vertical (1080×1920) promo: AI b-roll, the real app on a simulator, voiceover and music, edited in Remotion.

All generation uses the **roavvy-dev** GCP project, never prod.

```sh
npm install
python3 scripts/gen_broll.py        # Veo 3.1 Lite b-roll  → assets/broll/
python3 scripts/gen_voiceover.py    # Cloud TTS (Chirp3-HD) → assets/audio/vo*.wav
python3 scripts/gen_music.py        # Lyria → assets/audio/music_*.wav (music_bed.wav: ffmpeg crossfade)
python3 scripts/record_autopilot.py --device <udid> [--fresh] [--no-build]
python3 scripts/cut_app.py          # raw.mp4 + marks.json → assets/app/app_*.mp4
npm run render                      # → out/roavvy_promo_9x16.mp4
```

## App footage

`record_autopilot.py`:
1. Builds the dev flavour from `integration_test/promo/promo_autopilot.dart`, which is the real `main()` plus a driver that taps through the element tree.
2. With `--fresh`, seeds the simulator with GPS-tagged photos made from the b-roll stills. No personal photos are used.
3. Records with `simctl io recordVideo`.
4. Reads `PROMO_MARK:` lines from the unified log.

Use an **iOS 17.5** simulator. Avoid these:
- iOS 26.3 draws emoji flags as "?".
- On iOS 17 and later, `simctl privacy grant photos` still prompts. The script writes the photos TCC row the way a real "Allow Full Access" tap does.
- Keep the Simulator window visible, or rendering stalls.

Generated media is gitignored.
