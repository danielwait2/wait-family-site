#!/bin/bash
# Builds Wait Family for release. See "TestFlight" in README.md.
#   ./testflight.sh check    archive without signing or uploading
#   ./testflight.sh upload   sign, archive and send the build to TestFlight
set -euo pipefail
cd "$(dirname "$0")"

mode="${1:-}"
if [[ "$mode" != check && "$mode" != upload ]]; then
  echo "Usage: $0 check|upload" >&2
  exit 2
fi

export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"

if [[ "$mode" == upload ]]; then
  : "${APPLE_TEAM_ID:?Set APPLE_TEAM_ID}" "${ASC_KEY_ID:?Set ASC_KEY_ID}" "${ASC_ISSUER_ID:?Set ASC_ISSUER_ID}"
  key="${ASC_KEY_PATH:-$HOME/.appstoreconnect/AuthKey_$ASC_KEY_ID.p8}"
  [[ -f "$key" ]] || { echo "No App Store Connect key at $key" >&2; exit 1; }
  [[ -z "$(git status --porcelain -- .)" ]] || { echo "Commit or discard the changes in ios/ first" >&2; exit 1; }
fi

build="$(mktemp -d "${TMPDIR:-/tmp}/wait-family-release.XXXXXX")"
trap 'rm -rf "$build"' EXIT

archive=(xcodebuild archive -project WaitFamily.xcodeproj -scheme WaitFamily -configuration Release
  -destination "generic/platform=iOS" -derivedDataPath "$build/derived" -archivePath "$build/WaitFamily.xcarchive")

if [[ "$mode" == check ]]; then
  "${archive[@]}" CODE_SIGNING_ALLOWED=NO
  app="$build/WaitFamily.xcarchive/Products/Applications/WaitFamily.app"
  [[ -f "$app/PrivacyInfo.xcprivacy" ]] || { echo "The privacy manifest is missing from the app" >&2; exit 1; }
  echo "The release build works. Nothing was signed or uploaded."
  exit
fi

signing=(-allowProvisioningUpdates -authenticationKeyPath "$key" -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID")
"${archive[@]}" "${signing[@]}" DEVELOPMENT_TEAM="$APPLE_TEAM_ID"
xcodebuild -exportArchive -archivePath "$build/WaitFamily.xcarchive" -exportPath "$build/export" \
  -exportOptionsPlist Config/ExportOptions.plist "${signing[@]}"
echo "Uploaded $(git rev-parse --short HEAD). Apple takes a while to process it before TestFlight shows it."
