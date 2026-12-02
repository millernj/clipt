#!/bin/sh
# Builds and runs the development copy of clipt, or stops it.
#
# Usage: scripts/dev.sh [run] [app arguments...]   build, then (re)launch
#        scripts/dev.sh stop                        quit clipt
#
# Builds always go to DerivedData/ at the repo root, so there is only ever one
# development clipt.app. Set DEVELOPMENT_TEAM to sign with your own team.
set -eu

root="$(cd "$(dirname "$0")/.." && pwd)"
app="$root/DerivedData/Build/Products/Debug/clipt.app"
lsregister=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister

# Quits any running clipt, including an installed release: both share one
# bundle ID, history and settings, so only one should run at a time.
stop() {
  pkill -x clipt 2>/dev/null || return 0
  tries=0
  while pgrep -x clipt >/dev/null && [ "$tries" -lt 50 ]; do
    sleep 0.1
    tries=$((tries + 1))
  done
}

command="${1:-run}"
[ $# -gt 0 ] && shift

case "$command" in
  run)
    cd "$root"
    xcodegen generate --quiet
    xcodebuild build -project clipt.xcodeproj -scheme clipt -configuration Debug \
      -derivedDataPath DerivedData -destination "platform=macOS,arch=$(uname -m)" -quiet \
      ${DEVELOPMENT_TEAM:+DEVELOPMENT_TEAM="$DEVELOPMENT_TEAM"}
    # Rebuilding leaves the bundle's date alone, so Finder and Launch Services
    # keep showing a cached icon. A new date and re-registering refresh them.
    touch "$app"
    "$lsregister" -f "$app"
    stop
    if [ $# -gt 0 ]; then open "$app" --args "$@"; else open "$app"; fi
    ;;
  stop)
    stop
    ;;
  *)
    echo "usage: scripts/dev.sh [run [app arguments...] | stop]" >&2
    exit 64
    ;;
esac
