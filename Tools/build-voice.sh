#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -swift-version 5 -parse-as-library -O -import-objc-header Helper/Launch.h Sources/Brief.swift Sources/Longyan.swift Sources/VoiceRoutes.swift Helper/Voice.swift -o .build/T3Longyan
codesign --force -s - --identifier io.github.dlssd.T3Longyan .build/T3Longyan
