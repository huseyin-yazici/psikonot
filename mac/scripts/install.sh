#!/bin/bash
# Psikonot'u derleyip /Applications klasörüne kurar.
#
#   scripts/install.sh          # derle ve kur; uygulama açıksa yeniden aç
#   scripts/install.sh --dock   # ayrıca Dock'a sabitle (Dock'ta yoksa)
#
# Güvenlik: Psikonot seans kaydediyor ya da metne çeviriyorsa uygulama kapatılmaz;
# iş bitene kadar beklenir. Derleme başarısız olursa kurulu sürüme dokunulmaz.
set -euo pipefail

cd "$(dirname "$0")/.."
source scripts/lib.sh

DEST="/Applications/Psikonot.app"
STAGE="build/kurulum/Psikonot.app"

log() { echo "[$(date '+%H:%M:%S')] $*"; }

# Ayrı ara klasör: geliştirme sırasındaki `swift build` ile çakışmasın.
log "Derleniyor…"
CONFIG=release OUT="$STAGE" SCRATCH="build/kurulum-derleme" scripts/build-app.sh

if psikonot_busy; then
  log "Psikonot şu an $(psikonot_busy_reason); bitmesi bekleniyor…"
  while psikonot_busy; do sleep 20; done
  log "İş bitti, kuruluma devam."
fi

was_running=false
if psikonot_running; then
  was_running=true
  quit_psikonot
fi

# Önce yanına kopyala, sonra yer değiştir: yarım kalmış bir paket hiç kurulu kalmasın.
rm -rf "$DEST.yeni"
ditto "$STAGE" "$DEST.yeni"
rm -rf "$DEST"
mv "$DEST.yeni" "$DEST"
touch "$DEST"
# Finder ve Dock yeni simgeyi ve sürümü görsün.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST" >/dev/null 2>&1 || true
log "Kuruldu: $DEST"

if [[ "${1:-}" == "--dock" ]]; then
  if defaults read com.apple.dock persistent-apps 2>/dev/null | grep -q "/Applications/Psikonot.app/"; then
    log "Dock'ta zaten var."
  else
    defaults write com.apple.dock persistent-apps -array-add \
      "<dict><key>tile-data</key><dict><key>file-data</key><dict><key>_CFURLString</key><string>file:///Applications/Psikonot.app/</string><key>_CFURLStringType</key><integer>15</integer></dict></dict></dict>"
    killall Dock
    log "Dock'a sabitlendi."
  fi
fi

if $was_running; then
  # Arka planda aç: psikolog o an başka bir işle uğraşıyor olabilir.
  open -g --env PSIKONOT_ARKA_PLAN=1 "$DEST"
  log "Yeni sürüm arka planda açıldı."
fi
