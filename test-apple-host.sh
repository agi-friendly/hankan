#!/bin/zsh
set -euo pipefail
cd -- "${0:A:h}"
APP="$PWD/build/AppleHostSmoke.app"
mkdir -p "$APP/Contents/MacOS" build/swift-module-cache
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.geumcha.screen-translate.preview.hostcheck</string>
<key>CFBundleExecutable</key><string>AppleHostSmoke</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>15.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
PLIST
sources=(Sources/*.swift)
sources=(${sources:#Sources/main.swift})
xcrun swiftc -swift-version 5 -target arm64-apple-macosx15.0 \
  -module-cache-path "$PWD/build/swift-module-cache" \
  "${sources[@]}" Tools/AppleHostSmoke.swift -o "$APP/Contents/MacOS/AppleHostSmoke"
codesign --force --sign - "$APP"
"$APP/Contents/MacOS/AppleHostSmoke"
