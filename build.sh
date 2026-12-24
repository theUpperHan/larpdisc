#!/bin/bash
# Builds build/DJ LARP.app and signs it for this Mac.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
app="build/DJ LARP.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS"
cp "$(swift build -c release --show-bin-path)/DJLarp" "$app/Contents/MacOS/DJLarp"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>DJLarp</string>
<key>CFBundleIdentifier</key><string>com.theupperhan.djlarp</string>
<key>CFBundleName</key><string>DJ LARP</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
echo "Built $app"
