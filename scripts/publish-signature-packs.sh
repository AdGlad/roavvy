#!/usr/bin/env bash
# Publishes the Signature tee designs to Firebase Storage (M243), so the app
# picks up new or re-tuned designs without an app update.
#
#   scripts/publish-signature-packs.sh dev            # roavvy-dev
#   scripts/publish-signature-packs.sh prod --yes     # roavvy-prod (approved)
#   scripts/publish-signature-packs.sh dev --dry-run  # check + show, no upload
#
# Source: packages/design_studio/assets/signature/ (what the Lab writes).
# Uploads every pack listed in index.json, then index.json LAST, stamped with
#   "schema": 1  (bump only when an older app could not read the packs)
#   "rev":  a hash of the index + every pack, so any edit changes the index.
#   "needs": {pack: level} for packs that use an engine feature newer than
#            level 1 (FEATURE_LEVEL below). An app whose engine is older
#            skips just those packs and keeps every other design.
# The app only downloads packs when the index changes, and only keeps a
# download once every pack decodes, so a broken upload never replaces
# working designs. Draft packs are uploaded too; release builds hide them
# until "status" is "approved".
#
# Needs gcloud signed in with write access to the bucket.
set -euo pipefail

ENV="${1:-}"
shift || true
YES=0
DRY=0
for a in "$@"; do
  case "$a" in
    --yes) YES=1 ;;
    --dry-run) DRY=1 ;;
    *) echo "unknown option: $a" >&2; exit 2 ;;
  esac
done

case "$ENV" in
  dev) BUCKET="gs://roavvy-dev.firebasestorage.app" ;;
  prod)
    BUCKET="gs://roavvy-prod.firebasestorage.app"
    if [[ $YES -ne 1 && $DRY -ne 1 ]]; then
      echo "Publishing to PROD changes what every user sees." >&2
      echo "Re-run with --yes once it is approved." >&2
      exit 1
    fi
    ;;
  *) echo "usage: $0 dev|prod [--yes] [--dry-run]" >&2; exit 2 ;;
esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/packages/design_studio/assets/signature"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT

# Validate and stage: every listed pack exists, parses, and declares its id.
python3 - "$SRC" "$OUT" <<'PY'
import hashlib, json, os, sys
src, out = sys.argv[1], sys.argv[2]
index = json.load(open(os.path.join(src, "index.json")))
ids = index.get("packs")
if not isinstance(ids, list) or not ids:
    sys.exit("index.json needs a non-empty \"packs\" list")
# Engine level that introduced each recipe section (keep in sync with
# SignaturePackStore.engineLevel in the app).
FEATURE_LEVEL = {"flagGrid": 2, "cellStyle": 3, "detailInk": 5}  # M312: clip detail layer
# Template tokens that need a newer app (M251: group passport stamps).
TOKEN_LEVEL = {"{{passportTrips}}": 4}
def level(node):
    if isinstance(node, str):
        return max([1] + [lv for t, lv in TOKEN_LEVEL.items() if t in node])
    if isinstance(node, dict):
        own = max([FEATURE_LEVEL.get(k, 1) for k in node] or [1])
        return max([own] + [level(v) for v in node.values()])
    if isinstance(node, list):
        return max([1] + [level(v) for v in node])
    return 1
needs = {}
h = hashlib.sha256()
for pid in ids:
    name = f"{pid}.pack.json"
    raw = open(os.path.join(src, name), "rb").read()
    pack = json.loads(raw)
    if pack.get("id") != pid:
        sys.exit(f"{name} declares id {pack.get('id')!r}")
    lv = level(pack)
    if lv > 1:
        needs[pid] = lv
    h.update(name.encode() + b"\0" + raw + b"\0")
    open(os.path.join(out, name), "wb").write(raw)
    print(f"  {pid:22} {pack.get('status', '?')}" + (f"  needs engine {lv}" if lv > 1 else ""))
h.update(json.dumps(ids).encode())
staged = {"schema": 1, "rev": h.hexdigest()[:16], "packs": ids}
if needs:
    staged["needs"] = needs
with open(os.path.join(out, "index.json"), "w") as f:
    json.dump(staged, f, indent=2)
    f.write("\n")
print(f"  {len(ids)} packs, rev {staged['rev']}")
PY

if [[ $DRY -eq 1 ]]; then
  echo "dry run: would upload to $BUCKET/signature/"
  exit 0
fi

# Packs first, the index last: a client never sees an index that lists a
# pack which is not there yet.
gcloud storage cp --cache-control="no-cache, max-age=0" \
  "$OUT"/*.pack.json "$BUCKET/signature/"
gcloud storage cp --cache-control="no-cache, max-age=0" \
  "$OUT/index.json" "$BUCKET/signature/index.json"
echo "published to $BUCKET/signature/"
