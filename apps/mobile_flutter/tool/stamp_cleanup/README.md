# Passport stamp clean-up (M264)

A record of how the stamps in `assets/mobile_png` were cleaned on 2026-12-10.
`report.csv` lists every stamp, what changed, and open questions.

- `clean.py`: removes specks, sharpens, levels, centres, places the date.
- `p_*.py`: fixes for single stamps (spelling, printed dates, redrawn parts).
- `tunisia.py`: draws the two Tunisia stamps.

`common.py` points at the folders used for that run. The input was the artwork
as of commit 6250f83b, so check that out first: running it on cleaned stamps
would apply the fixes twice.
