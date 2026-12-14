#!/usr/bin/env bash
# Builds a release of NitNotch: archive, sign, optionally notarise, DMG, and an
# appcast entry for Sparkle. Reads its settings from release.env (see
# release.env.example). Publishing to GitHub is left to you: it prints the command.
#
#   scripts/release.sh 1.0.0 ["Release notes in one line"]
#
# Other settings files (a beta): NITNOTCH_ENV_FILE=beta.env scripts/release.sh 0.9.0
# There, NITNOTCH_APPCAST_FILE says which update feed to add to.

set -euo pipefail

VERSION="${1:?Usage: scripts/release.sh <version> [notes]}"
NOTES="${2:-}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST="$ROOT/dist"
cd "$ROOT"

# Settings come from release.env (or NITNOTCH_ENV_FILE) locally, or the environment in CI
ENV_FILE="${NITNOTCH_ENV_FILE:-release.env}"
if [ -f "$ENV_FILE" ]; then
  set -a; source "$ENV_FILE"; set +a
elif [ -z "${CI:-}" ]; then
  echo "$ENV_FILE missing: copy release.env.example and fill it in." >&2; exit 1
fi
APPCAST="${NITNOTCH_APPCAST_FILE:-site/appcast.xml}"

: "${NITNOTCH_GITHUB_REPO:=Nahom101-1/nitnotch}"
# Minutes since 2025, UTC: always increases, whatever the git history
BUILD="$(( ($(date -u +%s) - 1735689600) / 60 ))"
ARCHIVE="$DIST/NitNotch.xcarchive"
APP="$DIST/NitNotch.app"
DMG="$DIST/NitNotch-$VERSION.dmg"
DERIVED="$DIST/DerivedData"

if [ -n "$(git status --porcelain)" ]; then
  echo "Warning: uncommitted changes; the build won't match a commit." >&2
fi

if [ -n "${NITNOTCH_SIGN_IDENTITY:-}" ]; then
  SIGNING=(CODE_SIGN_STYLE=Manual "CODE_SIGN_IDENTITY=$NITNOTCH_SIGN_IDENTITY"
           "DEVELOPMENT_TEAM=${NITNOTCH_TEAM_ID:-}" OTHER_CODE_SIGN_FLAGS=--timestamp)
  echo "→ Signing with $NITNOTCH_SIGN_IDENTITY"
else
  # The hardened runtime is for notarisation; with an ad-hoc signature it would refuse
  # to load the embedded frameworks (library validation needs a team ID)
  SIGNING=(CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= ENABLE_HARDENED_RUNTIME=NO)
  echo "→ No Developer ID: ad-hoc signature (users allow it in System Settings → Privacy & Security)"
fi

rm -rf "$ARCHIVE" "$APP" "$DMG"
mkdir -p "$DIST"

echo "→ Archiving $VERSION ($BUILD)"
xcodebuild archive -quiet \
  -project NitNotch.xcodeproj -scheme NitNotch -configuration Release \
  -archivePath "$ARCHIVE" -derivedDataPath "$DERIVED" \
  MARKETING_VERSION="$VERSION" CURRENT_PROJECT_VERSION="$BUILD" \
  NITNOTCH_POLAR_ORG_ID="${NITNOTCH_POLAR_ORG_ID:-}" \
  NITNOTCH_POLAR_API_BASE="${NITNOTCH_POLAR_API_BASE:-}" \
  NITNOTCH_CHECKOUT_URL="${NITNOTCH_CHECKOUT_URL:-}" \
  NITNOTCH_PORTAL_URL="${NITNOTCH_PORTAL_URL:-}" \
  NITNOTCH_TELEMETRY_APP_ID="${NITNOTCH_TELEMETRY_APP_ID:-}" \
  NITNOTCH_FEEDBACK_URL="${NITNOTCH_FEEDBACK_URL:-}" \
  NITNOTCH_APPCAST_URL="${NITNOTCH_APPCAST_URL:-}" \
  NITNOTCH_SPARKLE_PUBLIC_KEY="${NITNOTCH_SPARKLE_PUBLIC_KEY:-}" \
  "${SIGNING[@]}"

ditto "$ARCHIVE/Products/Applications/NitNotch.app" "$APP"
if [ -z "${NITNOTCH_SIGN_IDENTITY:-}" ]; then
  # An ad-hoc signature is named by the build's hash, so macOS would drop the user's
  # privacy approvals (Automation for Spotify and Music) with every update. Name it by
  # the bundle ID instead; a Developer ID does this through the team ID.
  codesign --force -s - --preserve-metadata=entitlements,flags \
    -r='designated => identifier "com.nahom101.nitnotch"' "$APP"
fi
codesign --verify --deep --strict "$APP"

notarize() {
  [ -n "${NITNOTCH_NOTARY_PROFILE:-}" ] || return 0
  echo "→ Notarising $(basename "$1")"
  local upload="$1"
  if [ -d "$1" ]; then
    upload="$DIST/notarize.zip"
    ditto -c -k --keepParent "$1" "$upload"
  fi
  xcrun notarytool submit "$upload" --keychain-profile "$NITNOTCH_NOTARY_PROFILE" --wait
  xcrun stapler staple "$1"
  rm -f "$DIST/notarize.zip"
}
notarize "$APP"

echo "→ Making $(basename "$DMG")"
if command -v dmgbuild >/dev/null 2>&1; then
  Configuration/dmg/create_dmg.sh "$APP" "$DMG" "NitNotch"
else
  STAGE="$(mktemp -d)"
  ditto "$APP" "$STAGE/NitNotch.app"
  ln -s /Applications "$STAGE/Applications"
  hdiutil create -quiet -volname "NitNotch" -srcfolder "$STAGE" -ov -format UDZO "$DMG"
  rm -rf "$STAGE"
fi
[ -n "${NITNOTCH_SIGN_IDENTITY:-}" ] && codesign --sign "$NITNOTCH_SIGN_IDENTITY" --timestamp "$DMG"
notarize "$DMG"
# A fixed name too, so the website can always link to the newest one
cp "$DMG" "$DIST/NitNotch.dmg"

# Where the DMG is downloaded from: the website's downloads folder (works while the repo
# is private), or GitHub Releases when no site is set
if [ -n "${NITNOTCH_DOWNLOAD_BASE:-}" ]; then
  URL="${NITNOTCH_DOWNLOAD_BASE%/}/$(basename "$DMG")"
else
  URL="https://github.com/$NITNOTCH_GITHUB_REPO/releases/download/v$VERSION/$(basename "$DMG")"
fi
SIGN_UPDATE="$DERIVED/SourcePackages/artifacts/sparkle/Sparkle/bin/sign_update"
if [ -n "${NITNOTCH_SPARKLE_PUBLIC_KEY:-}" ] && [ -x "$SIGN_UPDATE" ]; then
  echo "→ Adding $VERSION to $APPCAST"
  # CI passes the private key as a file; locally sign_update finds it in the Keychain
  if [ -n "${SPARKLE_KEY_FILE:-}" ]; then
    SIGNATURE="$("$SIGN_UPDATE" --ed-key-file "$SPARKLE_KEY_FILE" "$DMG")"
  else
    SIGNATURE="$("$SIGN_UPDATE" "$DMG")"   # sparkle:edSignature="…" length="…"
  fi
  python3 - "$VERSION" "$BUILD" "$URL" "$SIGNATURE" "$NOTES" "$APPCAST" <<'PY'
import sys, html, email.utils
version, build, url, signature, notes, path = sys.argv[1:7]
feed = open(path).read()
description = f"\n      <description><![CDATA[<p>{html.escape(notes)}</p>]]></description>" if notes else ""
item = f"""    <item>
      <title>NitNotch {version}</title>
      <pubDate>{email.utils.formatdate(usegmt=True)}</pubDate>
      <sparkle:version>{build}</sparkle:version>
      <sparkle:shortVersionString>{version}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>{description}
      <enclosure url="{url}" type="application/octet-stream" {signature} />
    </item>
"""
marker = "    <language>en</language>\n"
assert marker in feed, "appcast.xml has no <language> line to insert after"
open(path, "w").write(feed.replace(marker, marker + item, 1))
PY
else
  echo "→ Skipping the appcast: no NITNOTCH_SPARKLE_PUBLIC_KEY (updates off for this build)"
fi


# Everything the website serves for this release
# The site links to the newest GitHub release; only the version it shows changes
sed -i '' -E "s/version: \"[0-9.]+\"/version: \"$VERSION\"/" site/app.js

echo
echo "Built $DMG"
echo "To publish (after checking the DMG):"
echo "  gh release create v$VERSION \"$DMG\" \"$DIST/NitNotch.dmg\" --repo $NITNOTCH_GITHUB_REPO --title \"NitNotch $VERSION\" --notes \"$NOTES\""
echo "  git -C \"$(dirname "$APPCAST")\" add \"$(basename "$APPCAST")\" && git -C \"$(dirname "$APPCAST")\" commit -m \"NitNotch $VERSION\" && git -C \"$(dirname "$APPCAST")\" push"
echo "Then publish the site (it now shows $VERSION): scripts/deploy-site"
