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

echo "2/4 构建 EchoCode 配音工作台…"
app=.build/EchoCode.app/Contents
rm -rf .build/EchoCode.app
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" \
  Sources/Brief.swift Sources/VoiceCatalog.swift Sources/VoiceRoutes.swift \
  Sources/Longyan.swift Sources/TimelineExporter.swift Sources/Installer.swift \
  Sources/SetupView.swift Sources/StudioModel.swift Sources/StudioViews.swift \
  Sources/Workspace.swift \
  -o "$app/MacOS/EchoCode"

swift Tools/Icon.swift
iconutil -c icns .build/EchoCode.iconset -o "$app/Resources/EchoCode.icns"

echo "3/4 构建 T3 朗读隔离助手与 AI 本地配音桥接 CLI…"
bash Tools/build-voice.sh
swiftc -O -swift-version 5 -parse-as-library -target "$(uname -m)-apple-macosx14.0" \
  Sources/Brief.swift Sources/VoiceCatalog.swift Sources/VoiceRoutes.swift \
  Sources/Longyan.swift Sources/TimelineExporter.swift Helper/EchoVoiceCLI.swift \
  -o .build/echo-voice
codesign --force -s - --identifier io.github.dlssd.EchoVoiceCLI .build/echo-voice

node Tools/recipe.cjs "$app/Resources/recipe.json"
cp Tools/longyan.js .build/T3Longyan .build/echo-voice LICENSE THIRD_PARTY_NOTICES.md "$app/Resources/"
cp Tools/Info.plist "$app/"

echo "4/4 签名校验…"
codesign --force -s - --identifier io.github.dlssd.EchoCode .build/EchoCode.app
codesign --verify --strict .build/EchoCode.app
echo "已构建 .build/EchoCode.app 与 .build/echo-voice"
