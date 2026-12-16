# M311: Line-art symbol pipeline and pilot set

Part of [M311–M316](m311-m316-plan.md). ADR-194. Area: `tools/symbol_lineart/`.

## Scope
- `tools/symbol_lineart/generate.py`: Vertex `gemini-2.5-flash-image` (REST,
  ADC token, `x-goog-user-project`), one subject per call, line-art prompt;
  writes `raw/<CC>/<slug>.png`. Skips existing files; `--reroll` to redo.
- `tools/symbol_lineart/process.py`: for each raw PNG
  - threshold to black lines; drop specks, frames (a component whose box
    covers most of the image but is thin) and ground lines (long, flat
    components at the bottom)
  - close small gaps in the outer contour (dilate, flood fill, erode)
  - MASK = inside of the outer contour; DETAIL = the lines
  - trace both with potrace → `assets/svg/<CC>/<slug>.svg` (mask) and
    `<slug>.detail.svg`; `assets/preview/<slug>.png` review sheet
  - fails a symbol (and says why) when the mask covers under 8% or over 85%
    of the image, or touches the edge
- `symbols.json`: country → symbols (slug, name, kind, prompt subject).
- Pilot: the 12 symbols in the plan.

## Acceptance
- All 12 pilot symbols pass the checks, with a contact sheet for owner
  review.
