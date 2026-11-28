#!/bin/sh
# Runs the ClipCore unit tests.
#
# With only the Command Line Tools installed, the out-of-process macro plugin
# server intermittently fails to load Swift Testing's macros ("plugin for module
# 'TestingMacros' not found"). Loading the plugin in-process avoids it. Under
# full Xcode the workaround isn't applied.
set -e
cd "$(dirname "$0")/../ClipCore"
dev="$(xcode-select -p)"
plugin="$dev/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
case "$dev" in
  */CommandLineTools)
    [ -f "$plugin" ] && set -- -Xswiftc -load-plugin-library -Xswiftc "$plugin" "$@" ;;
esac
exec swift test "$@"
