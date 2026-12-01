#!/bin/bash
# 编译并打包成可以双击打开的 ChordPractice.app（放在 dist/ 目录）
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/ChordPractice"

APP="dist/和弦练习.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/ChordPractice"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>和弦练习</string>
    <key>CFBundleDisplayName</key><string>和弦练习</string>
    <key>CFBundleIdentifier</key><string>local.chordpractice</string>
    <key>CFBundleExecutable</key><string>ChordPractice</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.music</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST

# 本机自签名，避免“已损坏”提示
codesign --force --deep --sign - "$APP"

echo "完成：$(pwd)/$APP"
echo "可以拖到“应用程序”文件夹，或者运行： open \"$APP\""
