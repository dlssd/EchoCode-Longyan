#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
swiftc -swift-version 5 Sources/Brief.swift Sources/Inbox.swift Sources/VoiceRoutes.swift Tests/Check.swift -o .build/check
.build/check "$@"
app=.build/EchoCode.app/Contents
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" Sources/*.swift -o "$app/MacOS/EchoCode"
swift Tools/Icon.swift
iconutil -c icns .build/EchoCode.iconset -o "$app/Resources/EchoCode.icns"
bash Tools/build-voice.sh
node Tools/recipe.cjs "$app/Resources/recipe.json"
cp Tools/longyan.js .build/T3Longyan LICENSE THIRD_PARTY_NOTICES.md "$app/Resources/"
cp Tools/Info.plist "$app/"
codesign --force -s - .build/EchoCode.app
codesign --verify --strict .build/EchoCode.app
echo "已构建 .build/EchoCode.app"
