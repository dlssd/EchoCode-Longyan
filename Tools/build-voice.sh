#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -parse-as-library -O -target arm64-apple-macosx14.0 \
  -import-objc-header Helper/Launch.h \
  Sources/Brief.swift Sources/Longyan.swift Sources/VoiceRoutes.swift Helper/Voice.swift \
  -o .build/T3Longyan-arm64
swiftc -swift-version 5 -parse-as-library -O -target x86_64-apple-macosx14.0 \
  -import-objc-header Helper/Launch.h \
  Sources/Brief.swift Sources/Longyan.swift Sources/VoiceRoutes.swift Helper/Voice.swift \
  -o .build/T3Longyan-x86_64
lipo -create .build/T3Longyan-arm64 .build/T3Longyan-x86_64 -output .build/T3Longyan
rm -f .build/T3Longyan-arm64 .build/T3Longyan-x86_64
codesign --force -s - --identifier io.github.dlssd.T3Longyan .build/T3Longyan
