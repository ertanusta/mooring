#!/bin/sh
# Compiles the app (without main.swift) with the tests and runs them. Needs only the Command Line Tools.
set -e
cd "$(dirname "$0")/.."
mkdir -p build
dev="$(xcode-select -p)"
case "$dev" in
  *CommandLineTools*) fw="$dev/Library/Developer/Frameworks"; lib="$dev/Library/Developer/usr/lib" ;;
  *) fw="$dev/Platforms/MacOSX.platform/Developer/Library/Frameworks"; lib="$dev/Platforms/MacOSX.platform/Developer/usr/lib" ;;
esac
plugins="$(dirname "$(dirname "$(xcrun -f swiftc)")")/lib/swift/host/plugins/testing"
swiftc -swift-version 6 -parse-as-library -F "$fw" -plugin-path "$plugins" \
  -Xlinker -rpath -Xlinker "$fw" -Xlinker -rpath -Xlinker "$lib" \
  Sources/Core/*.swift $(ls Sources/App/*.swift | grep -v main.swift) Tests/*.swift -o build/tests
exec build/tests "$@"
