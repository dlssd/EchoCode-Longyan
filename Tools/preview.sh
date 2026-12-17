#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
swiftc -D PREVIEW -parse-as-library -swift-version 5 Sources/*.swift Tools/Preview.swift -o .build/render
.build/render
