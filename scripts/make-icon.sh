#!/bin/zsh
# Rebuilds Resources/AppIcon.icns from the user's artwork. Run after changing the art.
# 128 px and up: art/helmet-windows-logo.png (windows in the visor), wordmark cropped off.
# Below 128 px the windows blur into a smudge, so those sizes use the plain helmet, art/helmet.png.
set -euo pipefail
cd "${0:A:h}/.."
B=.build-icon
rm -rf $B && mkdir -p $B Resources
swift scripts/crop-top.swift art/helmet-windows-logo.png $B/helmet-windows.png 860
swift scripts/make-icon.swift $B/helmet-windows.png $B/large.iconset
swift scripts/make-icon.swift art/helmet.png $B/small.iconset
mkdir $B/AppIcon.iconset
cp $B/large.iconset/*.png $B/AppIcon.iconset/
for f in icon_16x16.png icon_16x16@2x.png icon_32x32.png icon_32x32@2x.png; do cp $B/small.iconset/$f $B/AppIcon.iconset/; done
iconutil -c icns $B/AppIcon.iconset -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
