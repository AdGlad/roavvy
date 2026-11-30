#!/usr/bin/env bash
# Run Roavvy Dev (com.roavvy.dev → Firebase roavvy-dev). ADR-187 / M228.
# Extra arguments go to `flutter run`, e.g.
#   scripts/run-dev.sh -d <device-id> --dart-define=ROAVVY_COMMERCE=true
set -euo pipefail
cd "$(dirname "$0")/../apps/mobile_flutter"
exec flutter run --flavor dev --dart-define=ROAVVY_ENV=dev "$@"
