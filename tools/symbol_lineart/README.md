# Line-art symbols (M311, ADR-194)

National symbols drawn as black line art with interior detail, split into a
fill **mask** and a **detail** layer so the engine can paint the flag inside
the symbol and draw its lines on top (Flag Emblem design).

```
python3 -I generate.py [--only US,FR] [--reroll slug,...]   # Vertex gemini-2.5-flash-image, ~US$0.04 each
python3 -I process.py  [--only US,FR]                       # raw/ -> assets/svg/<CC>/<slug>.svg + .detail.svg
```

- `symbols.json`: country → symbols (`slug`, `name`, `kind`: animal |
  landmark | nature | plant, prompt `subject`). The kind picks the detail
  words in the prompt (anatomy for animals, architecture for landmarks).
- `raw/<CC>/<slug>.png`: the generated images (kept as the source; small).
- `assets/svg/<CC>/<slug>.svg`: the mask (inside of the outer contour);
  `<slug>.detail.svg`: the lines. Both traced with potrace on the same
  cropped canvas, so they line up.
- `assets/preview/<slug>.png`: review image (mask grey, lines black);
  `assets/report.json`: per-symbol checks.
- `process.py` drops frames, ground lines and specks, and fails a symbol
  whose mask is under 8% / over 85% of the image or touches the edge; re-roll
  those with `generate.py --reroll`.

Needs `gcloud auth` with Vertex access on the project (`roavvy-prod` by
default), `potrace`, numpy, scipy and Pillow. The art is AI-generated
(style only, no logos or text); every symbol goes through owner review
before it reaches the app (M315/M316).
