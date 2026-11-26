#!/bin/bash
# Psikonot.app paketini derler, imzalar ve isteğe bağlı olarak açar.
#
#   scripts/build-app.sh          # derle
#   scripts/build-app.sh --open   # derle ve çalıştır
#
# İmza: Apple Developer hesabı alınana kadar yerel (ad-hoc) imza kullanılır.
# Sertifikanız olduğunda SIGN_IDENTITY="Developer ID Application: ..." verin.
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${CONFIG:-release}"
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
APP="build/Psikonot.app"

swift build -c "$CONFIG"
BIN_DIR="$(swift build -c "$CONFIG" --show-bin-path)"

# Çalışan eski sürümü kapat; yoksa yeni paket açılmaz.
pkill -x Psikonot 2>/dev/null || true

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Psikonot" "$APP/Contents/MacOS/Psikonot"
cp Support/Info.plist "$APP/Contents/Info.plist"

codesign --force --sign "$SIGN_IDENTITY" \
  --options runtime \
  --entitlements Support/Psikonot.entitlements \
  "$APP"

echo "Hazır: $(pwd)/$APP"

if [[ "${1:-}" == "--open" ]]; then
  open "$APP"
fi
