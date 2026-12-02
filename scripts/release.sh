#!/bin/sh
# Builds a signed clipt release DMG: build/release/clipt-<version>.dmg.
#
# Runs on a developer's Mac and in CI (.github/workflows/release.yml). Needs
# XcodeGen, python3 (dmgbuild is installed into build/dmgbuild-venv), and the release certificate (scripts/make-signing-cert.sh), either in
# a keychain on the search list (such as the login keychain) or in the keychain
# named by RELEASE_KEYCHAIN.
#
# Usage: scripts/release.sh <version>       e.g. scripts/release.sh 0.2.0
#   RELEASE_IDENTITY  signing certificate common name (default: "clipt Release Signing")
#   RELEASE_KEYCHAIN  keychain holding it (default: the keychain search list)
#   BUILD_NUMBER      CFBundleVersion (default: commit count of HEAD, which only
#                     increases while releases are tagged along main's history)
#
# Xcode builds with ad-hoc signing. The app is then re-signed with the release
# identity, so the project's Apple Development settings stay as they are for
# local development, and Xcode never has to accept an untrusted certificate.
set -eu

version="${1:-}"
# CFBundleShortVersionString must be dotted numbers.
if ! printf '%s' "$version" | grep -Eq '^[0-9]+(\.[0-9]+){0,2}$'; then
  echo "usage: scripts/release.sh <version>   (e.g. 0.2.0, without a leading v)" >&2
  exit 64
fi

identity="${RELEASE_IDENTITY:-clipt Release Signing}"
DMGBUILD_VERSION=1.6.5
keychain="${RELEASE_KEYCHAIN:-}"

root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"

build_number="${BUILD_NUMBER:-$(git rev-list --count HEAD)}"
out="$root/build/release"
derived="$root/build/DerivedData"
app="$derived/Build/Products/Release/clipt.app"
dmg="$out/clipt-$version.dmg"

set --
[ -n "$keychain" ] && set -- --keychain "$keychain"

# The release certificate's SHA-1, which its designated requirement must name.
# (security takes the keychain as a bare argument; codesign takes --keychain.)
cert_sha1="$(security find-certificate -c "$identity" -Z ${keychain:+"$keychain"} 2>/dev/null \
  | awk '/^SHA-1 hash:/ { print $3; exit }')"
if [ -z "$cert_sha1" ]; then
  echo "error: no certificate named \"$identity\" in ${keychain:-the keychain search list}." >&2
  echo "Create one with scripts/make-signing-cert.sh and import the .p12." >&2
  exit 1
fi

# Signing needs the private key too, so check for the whole identity before the
# (slow) build. Untrusted self-signed identities are listed without -v.
if ! security find-identity -p codesigning ${keychain:+"$keychain"} | grep -qi "$cert_sha1"; then
  echo "error: found the \"$identity\" certificate ($cert_sha1) but not its private key." >&2
  echo "Identities available for code signing:" >&2
  security find-identity -p codesigning ${keychain:+"$keychain"} >&2 || true
  exit 1
fi

echo "==> clipt $version (build $build_number), signed by \"$identity\""

rm -rf "$derived" "$dmg"
mkdir -p "$out"

echo "==> Generating the Xcode project"
xcodegen generate --quiet

echo "==> Building"
xcodebuild build \
  -project clipt.xcodeproj -scheme clipt -configuration Release \
  -derivedDataPath "$derived" -destination 'generic/platform=macOS' \
  MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build_number" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= \
  CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO \
  -quiet

echo "==> Signing"
# Sign nested code first, then the app, by certificate hash rather than name so
# the identity is unambiguous. --preserve-metadata keeps any entitlements Xcode
# embedded (none today); the designated requirement is regenerated from the
# release certificate.
for nested in "$app"/Contents/Frameworks/* "$app"/Contents/PlugIns/* "$app"/Contents/XPCServices/*; do
  [ -e "$nested" ] || continue
  codesign --force --options runtime --timestamp=none --sign "$cert_sha1" "$@" "$nested"
done
codesign --force --options runtime --timestamp=none --preserve-metadata=entitlements \
  --sign "$cert_sha1" "$@" "$app"

echo "==> Verifying"
codesign --verify --deep --strict --verbose=2 "$app"

requirement="$(codesign -d -r- "$app" 2>&1 | sed -n 's/^designated => //p')"
echo "designated requirement: $requirement"
case "$requirement" in
  *cdhash*)
    echo "error: the designated requirement names a code hash, not the release certificate." >&2
    exit 1 ;;
esac
if ! printf '%s' "$requirement" | grep -qi "H\"$cert_sha1\""; then
  echo "error: the designated requirement doesn't name the release certificate ($cert_sha1)." >&2
  exit 1
fi

if ! codesign -d --verbose=2 "$app" 2>&1 | grep -q 'flags=.*runtime'; then
  echo "error: the hardened runtime is off." >&2
  exit 1
fi

# Xcode adds get-task-allow (debugger attach) to ad-hoc builds unless told not to.
if codesign -d --entitlements - "$app" 2>/dev/null | grep -q get-task-allow; then
  echo "error: the app has the get-task-allow entitlement." >&2
  exit 1
fi

plist="$app/Contents/Info.plist"
plist_version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$plist")"
plist_build="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$plist")"
if [ "$plist_version" != "$version" ] || [ "$plist_build" != "$build_number" ]; then
  echo "error: Info.plist says $plist_version ($plist_build), expected $version ($build_number)." >&2
  exit 1
fi

echo "==> Packaging $dmg"
# dmgbuild lays out the Finder window (background, icon positions) by writing
# .DS_Store directly, so it works headless in CI where scripting Finder doesn't.
venv="$root/build/dmgbuild-venv"
if ! "$venv/bin/python" -c "import importlib.metadata as m; assert m.version('dmgbuild') == '$DMGBUILD_VERSION'" 2>/dev/null; then
  rm -rf "$venv"
  python3 -m venv "$venv"
  "$venv/bin/pip" install --quiet --disable-pip-version-check "dmgbuild==$DMGBUILD_VERSION"
fi
"$venv/bin/dmgbuild" -s scripts/dmg/settings.py \
  -D app="$app" \
  -D icon="$app/Contents/Resources/AppIcon.icns" \
  -D background="$root/scripts/dmg/background.tiff" \
  "clipt $version" "$dmg" 2>&1 | grep -v "is deprecated" || true
[ -f "$dmg" ] || { echo "error: dmgbuild didn't produce $dmg." >&2; exit 1; }

echo "==> Done: $dmg"
