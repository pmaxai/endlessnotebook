#!/usr/bin/env bash
# Builds the Release app and hands it to App Store Connect with Apple's cloud signing.
#
# No certificate or private key is stored anywhere: the archive is built unsigned, and
# `xcodebuild -exportArchive` signs it with the team's cloud-managed Apple Distribution
# certificate, which Apple creates once and keeps. The App Store Connect API key needs the
# Admin role (or "Access to Cloud Managed Distribution Certificate").
#
# Required environment:
#   APPLE_TEAM_ID   ASC_KEY_ID   ASC_ISSUER_ID   ASC_KEY_P8 (contents of the .p8 file)
# Optional:
#   DESTINATION=upload   upload to App Store Connect / TestFlight (default)
#   DESTINATION=export   sign into an .ipa locally and print its signature, without uploading
set -euo pipefail

: "${APPLE_TEAM_ID:?APPLE_TEAM_ID is not set}"
: "${ASC_KEY_ID:?ASC_KEY_ID is not set}"
: "${ASC_ISSUER_ID:?ASC_ISSUER_ID is not set}"
: "${ASC_KEY_P8:?ASC_KEY_P8 is not set}"
DESTINATION="${DESTINATION:-upload}"

PROJECT="EndlessNotebook.xcodeproj"
SCHEME="EndlessNotebook"
WORK="${RUNNER_TEMP:-$(mktemp -d)}/release"
ARCHIVE="$WORK/EndlessNotebook.xcarchive"
EXPORT="$WORK/export"
KEY_PATH="$WORK/private_keys/AuthKey_${ASC_KEY_ID}.p8"

rm -rf "$WORK"
mkdir -p "$WORK/private_keys"
trap 'rm -f "$KEY_PATH"' EXIT

# The key may arrive with Windows line endings when pasted into the secret.
printf '%s\n' "$ASC_KEY_P8" | tr -d '\r' > "$KEY_PATH"
chmod 600 "$KEY_PATH"
if ! grep -q "BEGIN PRIVATE KEY" "$KEY_PATH"; then
  echo "::error title=ASC_KEY_P8::The secret does not look like a .p8 key (no BEGIN PRIVATE KEY line)."
  exit 1
fi

AUTH=(
  -allowProvisioningUpdates
  -authenticationKeyPath "$KEY_PATH"
  -authenticationKeyID "$ASC_KEY_ID"
  -authenticationKeyIssuerID "$ASC_ISSUER_ID"
)

echo "::group::Archive (unsigned)"
xcodebuild archive \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCHIVE" \
  DEVELOPMENT_TEAM="$APPLE_TEAM_ID" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY="" \
  | xcbeautify --renderer github-actions
echo "::endgroup::"

cat > "$WORK/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>method</key>
  <string>app-store-connect</string>
  <key>destination</key>
  <string>${DESTINATION}</string>
  <key>signingStyle</key>
  <string>automatic</string>
  <key>teamID</key>
  <string>${APPLE_TEAM_ID}</string>
  <key>manageAppVersionAndBuildNumber</key>
  <true/>
  <key>uploadSymbols</key>
  <true/>
</dict>
</plist>
PLIST

echo "::group::Sign with the cloud-managed certificate and ${DESTINATION}"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" \
  -exportPath "$EXPORT" \
  -exportOptionsPlist "$WORK/ExportOptions.plist" \
  "${AUTH[@]}"
echo "::endgroup::"

if [ -f "$EXPORT/DistributionSummary.plist" ]; then
  echo "::group::Distribution summary"
  plutil -p "$EXPORT/DistributionSummary.plist"
  echo "::endgroup::"
fi

if [ "$DESTINATION" = "export" ]; then
  IPA=$(find "$EXPORT" -name "*.ipa" -maxdepth 1 | head -1)
  UNPACKED="$WORK/unpacked"
  unzip -q -o "$IPA" -d "$UNPACKED"
  APP=$(find "$UNPACKED/Payload" -name "*.app" -maxdepth 1 | head -1)
  echo "::group::Signature check"
  codesign -dvv "$APP" 2>&1 | grep -E "Identifier|Authority|TeamIdentifier" || true
  echo "--- entitlements"
  codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -p - || true
  echo "--- bundle version"
  plutil -p "$APP/Info.plist" | grep -E "CFBundleShortVersionString|CFBundleVersion"
  echo "::endgroup::"
  codesign --verify --strict --deep -vv "$APP"
fi
