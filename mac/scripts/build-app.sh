#!/bin/bash
# Psikonot.app paketini derler, imzalar ve isteğe bağlı olarak açar.
#
#   scripts/build-app.sh          # derle (build/Psikonot.app)
#   scripts/build-app.sh --open   # derle ve çalıştır
#
# Ortam değişkenleri:
#   CONFIG        release (varsayılan) ya da debug
#   OUT           paketin yolu (varsayılan build/Psikonot.app)
#   SCRATCH       swift build ara dosyalarının klasörü (varsayılan .build)
#   SIGN_IDENTITY imza kimliği. Boşsa "Psikonot Yerel Imza" varsa o, yoksa yerel (ad-hoc) imza.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/lib.sh

CONFIG="${CONFIG:-release}"
APP="${OUT:-build/Psikonot.app}"
SCRATCH="${SCRATCH:-.build}"
SIGN_IDENTITY="${SIGN_IDENTITY:-$(default_sign_identity)}"

swift build -c "$CONFIG" --scratch-path "$SCRATCH"
BIN_DIR="$(swift build -c "$CONFIG" --scratch-path "$SCRATCH" --show-bin-path)"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Psikonot" "$APP/Contents/MacOS/Psikonot"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp Support/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --sign "$SIGN_IDENTITY" \
  --options runtime \
  --entitlements Support/Psikonot.entitlements \
  "$APP"

echo "Hazır: $(pwd)/$APP (imza: $([[ "$SIGN_IDENTITY" == "-" ]] && echo yerel || echo "$SIGN_IDENTITY"))"

if [[ "${1:-}" == "--open" ]]; then
  if psikonot_busy; then
    echo "Psikonot şu an $(psikonot_busy_reason). Kapatılmadı; iş bitince tekrar deneyin." >&2
    exit 1
  fi
  # Çalışan eski sürümü kapat; yoksa yeni paket açılmaz.
  quit_psikonot
  open "$APP"
fi
