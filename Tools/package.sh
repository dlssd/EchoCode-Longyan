#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app=.build/EchoCode.app
codesign --verify --strict "$app"
codesign --verify --strict "$app/Contents/Resources/T3Longyan"
codesign --verify --strict "$app/Contents/Resources/echo-voice"
lipo -info "$app/Contents/MacOS/EchoCode" | grep -q "arm64"
lipo -info "$app/Contents/MacOS/EchoCode" | grep -q "x86_64"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")
name="EchoCode-Longyan-$version-macos-universal.dmg"
stage=$(mktemp -d .build/package.XXXXXX)
trap 'rm -rf "$stage"' EXIT
ditto --norsrc --noextattr "$app" "$stage/EchoCode.app"
cp Tools/QuickStart.txt "$stage/使用说明 - Quick Start.txt"
ln -s /Applications "$stage/Applications"
hdiutil create -ov -format UDZO -fs HFS+ -volname "EchoCode Longyan $version" -srcfolder "$stage" ".build/$name"
cd .build
hdiutil verify "$name"
shasum -a 256 "$name" > "$name.sha256"
shasum -a 256 -c "$name.sha256"
