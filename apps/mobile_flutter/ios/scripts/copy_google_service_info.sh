#!/bin/sh
# Copies the Firebase config for the build's flavor into the app bundle
# (M228, ADR-187). Run by the "Copy GoogleService-Info.plist" build phase.
#
#   ios/config/prod/GoogleService-Info.plist   roavvy-prod, bundle com.roavvy.prod
#   ios/config/dev/GoogleService-Info.plist    roavvy-dev,  bundle com.roavvy.dev
#
# Both files are git-ignored (download them from the Firebase console →
# Project settings → Your apps). FLAVOR comes from ios/config/<flavor>.xcconfig.
set -e
FLAVOR="${FLAVOR:-prod}"
SRC="${SRCROOT}/config/${FLAVOR}/GoogleService-Info.plist"
DEST="${TARGET_BUILD_DIR}/${UNLOCALIZED_RESOURCES_FOLDER_PATH}/GoogleService-Info.plist"

# Migration: before M228 the prod plist lived in ios/Runner/.
if [ ! -f "${SRC}" ] && [ "${FLAVOR}" = "prod" ] && [ -f "${SRCROOT}/Runner/GoogleService-Info.plist" ]; then
  echo "warning: using ios/Runner/GoogleService-Info.plist — move it to ios/config/prod/ (M228)"
  SRC="${SRCROOT}/Runner/GoogleService-Info.plist"
fi

if [ ! -f "${SRC}" ]; then
  if [ "${FLAVOR}" = "prod" ]; then
    echo "error: ${SRC} is missing — the prod app cannot be built without it."
    exit 1
  fi
  # Dev until M227 registers the Roavvy Dev app in roavvy-dev.
  echo "warning: ${SRC} is missing — Roavvy Dev will not reach Firebase until M227 adds it."
  rm -f "${DEST}"
  exit 0
fi

# Never ship one environment's config inside the other environment's app.
PLIST_BUNDLE=$(/usr/libexec/PlistBuddy -c "Print :BUNDLE_ID" "${SRC}" 2>/dev/null || true)
if [ -n "${PLIST_BUNDLE}" ] && [ "${PLIST_BUNDLE}" != "${PRODUCT_BUNDLE_IDENTIFIER}" ]; then
  echo "error: ${SRC} is for ${PLIST_BUNDLE}, but this build is ${PRODUCT_BUNDLE_IDENTIFIER}."
  exit 1
fi

cp "${SRC}" "${DEST}"
echo "Copied ${FLAVOR} GoogleService-Info.plist"
