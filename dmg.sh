#!/bin/zsh
# build/SesliYaz.dmg dosyasını üretir (geçici imzalı, Apple onaylı değil).
set -euo pipefail
cd "${0:h}"
SIGN_IDENTITY=- ./build.sh
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
ditto build/SesliYaz.app "$stage/SesliYaz.app"
ln -s /Applications "$stage/Applications"
hdiutil create -quiet -ov -volname SesliYaz -srcfolder "$stage" -format UDZO build/SesliYaz.dmg
echo "Hazır: build/SesliYaz.dmg"
