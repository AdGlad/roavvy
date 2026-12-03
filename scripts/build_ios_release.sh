#!/usr/bin/env bash
# M189 / ADR-180: build the App Store IPA for the free (commerce-off) app.
# M228 / ADR-187: always the prod flavor (com.roavvy.prod → roavvy-prod).
# M247 / ADR-189: --commerce compiles tees in. Who sees them is then decided
# at runtime by the Firestore flag feature_flags/commerce (fails closed), so a
# commerce build shows tees only to the accounts that flag lets in.
#
# Usage: scripts/build_ios_release.sh [--dry-run] [--commerce] [--build-number N] [extra flutter args]
#
# Refuses to build if any argument or environment variable would turn on
# commerce (other than --commerce) or a dev tool, or if the entrypoint is
# anything but lib/main.dart.
set -euo pipefail

FORBIDDEN=(ROAVVY_COMMERCE STUDIO_V2 STUDIO_V2_TRACE)
DRY_RUN=0
COMMERCE=0
ARGS=()

fail() { echo "build_ios_release: REFUSED: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run) DRY_RUN=1 ;;
    --commerce) COMMERCE=1 ;;
    --build-number) ARGS+=("--build-number=$2"); shift ;;
    -t|--target) [[ "$2" == "lib/main.dart" ]] || fail "target must be lib/main.dart (got $2)"; shift ;;
    --target=*) [[ "${1#--target=}" == "lib/main.dart" ]] || fail "target must be lib/main.dart (got ${1#--target=})" ;;
    --flavor|--flavor=*) fail "the release script always builds --flavor prod" ;;
    --dart-define-from-file*) fail "--dart-define-from-file is not allowed; pass defines explicitly" ;;
    --debug|--profile) fail "$1: only release builds are allowed" ;;
    *)
      [[ "$1" == *"ROAVVY_ENV="* || ( "$1" == "--dart-define" && "${2:-}" == ROAVVY_ENV=* ) ]] \
        && fail "ROAVVY_ENV is set by the script (prod)"
      for key in "${FORBIDDEN[@]}"; do
        [[ "$1" == *"$key="* ]] && fail "$key must not be set in a release build"
        [[ "$1" == "--dart-define" && "${2:-}" == "$key="* ]] && fail "$key must not be set in a release build"
      done
      ARGS+=("$1") ;;
  esac
  shift
done

# Defines can also leak in through the environment of some CI wrappers.
for key in "${FORBIDDEN[@]}"; do
  [[ -z "${!key:-}" ]] || fail "environment variable $key is set"
done
[[ -z "${DART_DEFINES:-}" ]] || fail "DART_DEFINES is set in the environment"

[[ $COMMERCE -eq 1 ]] && ARGS+=("--dart-define=ROAVVY_COMMERCE=true")

CMD=(flutter build ipa --release --flavor prod --dart-define=ROAVVY_ENV=prod -t lib/main.dart ${ARGS[@]+"${ARGS[@]}"})
echo "build_ios_release: ${CMD[*]}"
[[ $DRY_RUN -eq 1 ]] && exit 0

cd "$(dirname "$0")/../apps/mobile_flutter"
"${CMD[@]}"
