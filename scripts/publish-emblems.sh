#!/usr/bin/env bash
# Publishes the Flag Emblem art to Firebase Storage (M315) so the app can
# download each emblem on demand and cache it, instead of bundling ~11 MB.
#
#   scripts/publish-emblems.sh dev            # roavvy-dev
#   scripts/publish-emblems.sh prod --yes     # roavvy-prod (approved)
#
# Uploads emblems/<CC>/<slug>.svg (the aligned set, tools/emblems/assets),
# line art masks + <slug>.detail.svg (tools/symbol_lineart/assets/svg), and
# emblems/index.json LAST: {"CC": ["slug", ...]}, each country's default
# emblem (the flag_emblem pack's override) first, then line art, then the
# rest. Needs gcloud with write access to the bucket.
set -euo pipefail
ENV="${1:-}"; YES=0; [ "${2:-}" = "--yes" ] && YES=1
case "$ENV" in
  dev) BUCKET=gs://roavvy-dev.firebasestorage.app ;;
  prod) BUCKET=gs://roavvy-prod.firebasestorage.app
        [ "$YES" = 1 ] || { echo "prod needs --yes (owner approval)" >&2; exit 2; } ;;
  *) echo "usage: $0 dev|prod [--yes]" >&2; exit 2 ;;
esac
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
python3 - "$ROOT" "$STAGE" <<'PY'
import json, os, shutil, sys
root, stage = sys.argv[1], sys.argv[2]
idx = json.load(open(f'{root}/tools/emblems/index.json'))
pack = json.load(open(f'{root}/packages/design_studio/assets/signature/flag_emblem.pack.json'))
line = f'{root}/tools/symbol_lineart/assets/svg'
out = {}
for cc in sorted(set(idx) | {d for d in os.listdir(line) if len(d) == 2}):
    os.makedirs(f'{stage}/{cc}', exist_ok=True)
    slugs = []
    ld = f'{line}/{cc}'
    if os.path.isdir(ld):
        for f in sorted(os.listdir(ld)):
            if f.endswith('.svg'):
                shutil.copyfile(f'{ld}/{f}', f'{stage}/{cc}/{f}')
                if not f.endswith('.detail.svg'):
                    slugs.append(f[:-4])
    for e in idx.get(cc, []):
        src = f'{root}/tools/emblems/assets/{cc}/{e["slug"]}.svg'
        if os.path.exists(src):
            shutil.copyfile(src, f'{stage}/{cc}/{e["slug"]}.svg')
            if e['slug'] not in slugs:
                slugs.append(e['slug'])
    default = pack['overrides'].get(cc.lower(), {}).get('params', {}).get('clip.code')
    if default in slugs:
        slugs.remove(default)
        slugs.insert(0, default)
    if slugs:
        out[cc] = slugs
json.dump(out, open(f'{stage}/index.json', 'w'), separators=(',', ':'))
print(f'{sum(len(v) for v in out.values())} emblems, {len(out)} countries')
PY
gsutil -m -q cp -r "$STAGE"/[A-Z][A-Z] "$BUCKET/emblems/"
gsutil -q -h "Cache-Control:no-cache" cp "$STAGE/index.json" "$BUCKET/emblems/index.json"
echo "published to $BUCKET/emblems/"
