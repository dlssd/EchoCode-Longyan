#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build

echo "1/4 运行单元测试…"
swiftc -swift-version 5 \
  Sources/Brief.swift Sources/VoiceCatalog.swift Sources/VoiceRoutes.swift \
  Sources/Longyan.swift Sources/TimelineExporter.swift Tests/Check.swift \
  -o .build/check
.build/check "$@"

echo "2/4 构建 EchoCode 通用版（Apple Silicon arm64 + Intel x86_64）…"
app=.build/EchoCode.app/Contents
rm -rf .build/EchoCode.app
mkdir -p "$app/MacOS" "$app/Resources"

APP_SOURCES=(
  Sources/Brief.swift Sources/VoiceCatalog.swift Sources/VoiceRoutes.swift
  Sources/Longyan.swift Sources/TimelineExporter.swift Sources/Installer.swift
  Sources/SetupView.swift Sources/StudioModel.swift Sources/StudioViews.swift
  Sources/Workspace.swift
)

swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macosx14.0 \
  "${APP_SOURCES[@]}" -o .build/EchoCode-arm64
swiftc -O -swift-version 5 -parse-as-library -target x86_64-apple-macosx14.0 \
  "${APP_SOURCES[@]}" -o .build/EchoCode-x86_64
lipo -create .build/EchoCode-arm64 .build/EchoCode-x86_64 -output "$app/MacOS/EchoCode"
rm -f .build/EchoCode-arm64 .build/EchoCode-x86_64

swift Tools/Icon.swift
iconutil -c icns .build/EchoCode.iconset -o "$app/Resources/EchoCode.icns"

echo "3/4 构建通用版 T3 朗读隔离助手与 AI 本地配音桥接 CLI…"
bash Tools/build-voice.sh

CLI_SOURCES=(
  Sources/Brief.swift Sources/VoiceCatalog.swift Sources/VoiceRoutes.swift
  Sources/Longyan.swift Sources/TimelineExporter.swift Helper/EchoVoiceCLI.swift
)
swiftc -O -swift-version 5 -parse-as-library -target arm64-apple-macosx14.0 \
  "${CLI_SOURCES[@]}" -o .build/echo-voice-arm64
swiftc -O -swift-version 5 -parse-as-library -target x86_64-apple-macosx14.0 \
  "${CLI_SOURCES[@]}" -o .build/echo-voice-x86_64
lipo -create .build/echo-voice-arm64 .build/echo-voice-x86_64 -output .build/echo-voice
rm -f .build/echo-voice-arm64 .build/echo-voice-x86_64
codesign --force -s - --identifier io.github.dlssd.EchoVoiceCLI .build/echo-voice

node Tools/recipe.cjs "$app/Resources/recipe.json"
cp Tools/longyan.js .build/T3Longyan .build/echo-voice LICENSE THIRD_PARTY_NOTICES.md "$app/Resources/"
cp Tools/Info.plist "$app/"

echo "4/4 架构与签名校验…"
lipo -info "$app/MacOS/EchoCode" .build/T3Longyan .build/echo-voice
codesign --force -s - --identifier io.github.dlssd.EchoCode .build/EchoCode.app
codesign --verify --strict .build/EchoCode.app
echo "已构建通用版 .build/EchoCode.app 与 .build/echo-voice（Apple Silicon + Intel Mac）"
