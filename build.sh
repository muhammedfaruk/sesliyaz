#!/bin/zsh
# build/SesliYaz.app dosyasını üretir.
set -euo pipefail
cd "${0:h}"
swift build -c release
app=build/SesliYaz.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp .build/release/SesliYaz "$app/Contents/MacOS/"
# Yerel dosya yollarını içeren hata ayıklama bilgisini çıkar.
strip -S -x "$app/Contents/MacOS/SesliYaz"
cp Info.plist "$app/Contents/"
# Sabit bir sertifikayla imzalanınca macOS izinleri yeniden derlemede kaybolmaz.
identity=${SIGN_IDENTITY:-$(security find-identity -v -p codesigning | awk '/Apple Development/{print $2; exit}')}
codesign --force --sign "${identity:--}" "$app"
echo "Hazır: $app"
