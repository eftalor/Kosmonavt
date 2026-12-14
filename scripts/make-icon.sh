#!/bin/zsh
# Rebuilds Resources/AppIcon.icns from art/helmet.png (the user's artwork). Run after changing the art.
set -euo pipefail
cd "${0:A:h}/.."
rm -rf .build-icon && mkdir -p .build-icon Resources
swift scripts/make-icon.swift art/helmet.png .build-icon/AppIcon.iconset
iconutil -c icns .build-icon/AppIcon.iconset -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
