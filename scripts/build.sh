#!/bin/bash
# Build a preview of Will Do It with Command Line Tools only.
# Output: build/FloatingNotes.app
# This script never copies the app into /Applications.

set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SDK="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
if [[ ! -d "$SDK" ]]; then
  echo "找不到 macOS SDK：$SDK" >&2
  echo "请先安装 Xcode Command Line Tools，并确认 SDK 目录名是 MacOSX26.5.sdk。" >&2
  exit 1
fi

APP="$ROOT/build/FloatingNotes.app"
BIN="$APP/Contents/MacOS/FloatingNotes"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$ROOT/.build/modulecache"

SRCS=()
while IFS= read -r file; do
  SRCS+=("$file")
done < <(find "$ROOT/Sources/FloatingNotes" -name '*.swift' | sort)

if [[ ${#SRCS[@]} -eq 0 ]]; then
  echo "没有找到 Swift 源文件。" >&2
  exit 1
fi

swiftc -O -swift-version 5 \
  -target arm64-apple-macosx14.0 \
  -sdk "$SDK" \
  -module-cache-path "$ROOT/.build/modulecache" \
  -parse-as-library \
  -module-name FloatingNotes \
  -framework AppKit \
  -framework SwiftUI \
  -framework Carbon \
  -framework UserNotifications \
  -framework Combine \
  -framework EventKit \
  -framework CoreFoundation \
  -framework ServiceManagement \
  -framework UniformTypeIdentifiers \
  "${SRCS[@]}" \
  -o "$BIN"

cp "$ROOT/Info.plist" "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

codesign --force --sign - "$APP"
codesign --verify --verbose=2 "$APP"

echo "预览包已生成：$APP"
echo "不会复制到 /Applications。"
