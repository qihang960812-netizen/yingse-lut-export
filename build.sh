#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build/modules
target="$(uname -m)-apple-macosx14.0"
flags=(-swift-version 5 -target "$target" -module-cache-path "$PWD/.build/modules")
xcrun clang -target "$target" -O3 -Wall -c Sources/Cube.c -o .build/Cube.o
bridge=(-import-objc-header Sources/Cube.h .build/Cube.o -lz)
case "${1:-build}" in
  test|test-export)
    xcrun swiftc "${flags[@]}" Sources/{Inspect,Media}.swift Tests/main.swift "${bridge[@]}" -o .build/tests
    if [[ "$1" == test-export ]]; then .build/tests --export; else .build/tests; fi
    exit 0 ;;
  build) ;;
  *) echo 'Usage: bash build.sh [build|test|test-export]' >&2; exit 2 ;;
esac
app=".build/映色 LUT 导出.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" .build/Art.iconset
plutil -lint Info.plist
cp Info.plist "$app/Contents/"
xcrun swiftc "${flags[@]}" Tools/Icon.swift -o .build/icon
.build/icon .build/Art.iconset "$app/Contents/Resources/Icon.icns"
cp .build/Mark.png "$app/Contents/Resources/"
xcrun swiftc "${flags[@]}" -O Sources/*.swift "${bridge[@]}" -o "$app/Contents/MacOS/YingSe"
codesign --force --sign - "$app"
codesign --verify --strict --deep "$app"
printf '已构建 %s\n' "$PWD/$app"
