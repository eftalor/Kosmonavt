#!/bin/zsh
# Builds Kosmonavt.app in this folder. Usage: ./build.sh [--install]
# Signs with the local identity "Kosmonavt Dev" (scripts/make-cert.sh), so Accessibility stays granted.
set -euo pipefail
cd "${0:A:h}"
VERSION=$(<VERSION)
ARM=(-c release --triple arm64-apple-macosx26.0 --scratch-path .build-arm64 --product Kosmonavt)
X86=(-c release --triple x86_64-apple-macosx26.0 --scratch-path .build-x86 --product Kosmonavt)
swift build $ARM
swift build $X86
ARM_BIN=$(swift build $ARM --show-bin-path)/Kosmonavt
X86_BIN=$(swift build $X86 --show-bin-path)/Kosmonavt
APP=Kosmonavt.app
rm -rf $APP
mkdir -p $APP/Contents/MacOS $APP/Contents/Resources
lipo -create "$ARM_BIN" "$X86_BIN" -output $APP/Contents/MacOS/Kosmonavt
cp Resources/AppIcon.icns $APP/Contents/Resources/AppIcon.icns   # from art/helmet.png via scripts/make-icon.sh
cat > $APP/Contents/Info.plist <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.kosmonavt</string>
  <key>CFBundleName</key><string>Kosmonavt</string>
  <key>CFBundleExecutable</key><string>Kosmonavt</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>An opinionated window manager for macOS Spaces.</string>
</dict></plist>
PLIST
# Hardened runtime: no DYLD_INSERT_LIBRARIES, so nothing else can run code under Kosmonavt's Accessibility permission.
codesign --force --options runtime -s "Kosmonavt Dev" $APP
if [[ "${1:-}" == "--install" ]]; then
  pkill -x Kosmonavt || true
  rm -rf /Applications/$APP && cp -R $APP /Applications/
  echo "Installed to /Applications/$APP"
fi
echo "Built $PWD/$APP"
