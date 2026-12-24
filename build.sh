#!/bin/bash
# Builds build/LarpDisc.app and signs it for this Mac.
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
app="build/LarpDisc.app"
rm -rf "$app"; mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Themes"
cp themes/*.larpdisc "$app/Contents/Resources/Themes/"
cp -R themes/*.larpdiscpack "$app/Contents/Resources/Themes/"
cp icon/AppIcon.icns icon/Document.icns "$app/Contents/Resources/"
cp "$(swift build -c release --show-bin-path)/LarpDisc" "$app/Contents/MacOS/LarpDisc"
cat > "$app/Contents/Info.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>LarpDisc</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>com.theupperhan.larpdisc</string>
<key>CFBundleName</key><string>LarpDisc</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>0.1.0</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>UTExportedTypeDeclarations</key><array><dict>
<key>UTTypeIdentifier</key><string>com.theupperhan.larpdisc.theme</string>
<key>UTTypeDescription</key><string>LarpDisc theme</string>
<key>UTTypeIconFile</key><string>Document</string>
<key>UTTypeConformsTo</key><array><string>public.text</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>larpdisc</string><string>djlarp</string></array></dict>
</dict>
<dict>
<key>UTTypeIdentifier</key><string>com.theupperhan.larpdisc.pack</string>
<key>UTTypeDescription</key><string>LarpDisc pack</string>
<key>UTTypeIconFile</key><string>Document</string>
<key>UTTypeConformsTo</key><array><string>com.apple.package</string></array>
<key>UTTypeTagSpecification</key><dict><key>public.filename-extension</key><array><string>larpdiscpack</string><string>djlarpack</string></array></dict>
</dict></array>
<key>CFBundleDocumentTypes</key><array>
<dict><key>CFBundleTypeName</key><string>LarpDisc pack</string><key>CFBundleTypeIconFile</key><string>Document</string><key>CFBundleTypeRole</key><string>Editor</string><key>LSHandlerRank</key><string>Owner</string><key>LSTypeIsPackage</key><true/>
<key>LSItemContentTypes</key><array><string>com.theupperhan.larpdisc.pack</string></array></dict>
<dict><key>CFBundleTypeName</key><string>LarpDisc theme</string><key>CFBundleTypeIconFile</key><string>Document</string><key>CFBundleTypeRole</key><string>Editor</string><key>LSHandlerRank</key><string>Owner</string>
<key>LSItemContentTypes</key><array><string>com.theupperhan.larpdisc.theme</string></array></dict>
<dict><key>CFBundleTypeName</key><string>Audio</string><key>CFBundleTypeRole</key><string>Viewer</string><key>LSHandlerRank</key><string>None</string>
<key>LSItemContentTypes</key><array><string>public.audio</string></array></dict>
</array>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
P
codesign --force --sign - "$app"
echo "Built $app"
