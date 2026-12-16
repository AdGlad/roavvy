#!/bin/sh
# Copy GPS/date-tagged test photos into the running Android emulator and index
# them so the photo scan finds them. Photos come from seed_simulator_photos.py
# (run it once with --no-add to generate ~/roavvy-sim-photos).
# Usage: tools/seed_android_photos.sh [photo_dir]
DIR="${1:-$HOME/roavvy-sim-photos}"
ADB="${ANDROID_HOME:-$HOME/Library/Android/sdk}/platform-tools/adb"
[ -d "$DIR" ] || { echo "No photos in $DIR: run tools/seed_simulator_photos.py --no-add first"; exit 1; }
"$ADB" shell mkdir -p /sdcard/DCIM/Camera
"$ADB" push "$DIR/." /sdcard/DCIM/Camera/ || exit 1
"$ADB" shell content call --uri content://media --method scan_volume --arg external_primary >/dev/null
echo "Photos indexed: $("$ADB" shell content query --uri content://media/external/images/media --projection _id | grep -c Row)"
