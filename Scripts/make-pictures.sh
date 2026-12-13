#!/bin/bash
# Regenerates the README's animation, docs/switching.gif, from the app's own code. It is
# drawn off screen: nothing appears on the real one.
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=.build/pictures
mkdir -p "$OUT"
# Everything but the app's entry point, with the same settings as Package.swift.
swiftc -O -parse-as-library -swift-version 6 -default-isolation MainActor \
    $(ls Sources/Switch/*.swift | grep -v AppDelegate.swift) Scripts/pictures/*.swift -o "$OUT/pictures" 2>&1 \
    | { grep -v "ld: warning: search path" || true; }
"$OUT/pictures" docs
