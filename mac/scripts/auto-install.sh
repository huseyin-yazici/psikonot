#!/bin/bash
# Kod değiştikçe Psikonot'u otomatik derleyip /Applications'a kuran izleyiciyi yönetir.
#
#   scripts/auto-install.sh ac      # izleyiciyi kur ve başlat (oturum açılışında da başlar)
#   scripts/auto-install.sh kapat   # durdur ve kaldır
#   scripts/auto-install.sh durum   # çalışıyor mu, son kayıtlar
#
# İzleyici bir launchd ajanıdır (~/Library/LaunchAgents/com.psikonot.otomatik-kurulum.plist).
# Kayıtlar: ~/Library/Logs/Psikonot/otomatik-kurulum.log
set -euo pipefail

cd "$(dirname "$0")/.."
MAC_DIR="$(pwd)"
LABEL="com.psikonot.otomatik-kurulum"
PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
TOOL_DIR="$HOME/Library/Application Support/Psikonot/Gelistirme"
TOOL="$TOOL_DIR/otomatik-kurulum"
LOG_DIR="$HOME/Library/Logs/Psikonot"
LOG="$LOG_DIR/otomatik-kurulum.log"
DOMAIN="gui/$(id -u)"

case "${1:-durum}" in
  ac)
    mkdir -p "$TOOL_DIR" "$LOG_DIR" "$(dirname "$PLIST")"
    swiftc -O -o "$TOOL" tools/otomatik-kurulum/main.swift
    cat > "$PLIST" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>Label</key>
	<string>$LABEL</string>
	<key>ProgramArguments</key>
	<array>
		<string>$TOOL</string>
		<string>$MAC_DIR</string>
	</array>
	<key>RunAtLoad</key>
	<true/>
	<key>KeepAlive</key>
	<true/>
	<key>Nice</key>
	<integer>5</integer>
	<key>EnvironmentVariables</key>
	<dict>
		<key>PATH</key>
		<string>/usr/bin:/bin:/usr/sbin:/sbin</string>
	</dict>
	<key>StandardOutPath</key>
	<string>$LOG</string>
	<key>StandardErrorPath</key>
	<string>$LOG</string>
</dict>
</plist>
EOF
    launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
    launchctl bootstrap "$DOMAIN" "$PLIST"
    echo "Otomatik kurulum açık. Kod değişince ~10 sn sonra derlenip kurulur."
    echo "Kayıtlar: $LOG"
    ;;
  kapat)
    launchctl bootout "$DOMAIN/$LABEL" 2>/dev/null || true
    rm -f "$PLIST" "$TOOL"
    echo "Otomatik kurulum kapatıldı."
    ;;
  durum)
    if launchctl print "$DOMAIN/$LABEL" >/dev/null 2>&1; then
      echo "Otomatik kurulum açık."
    else
      echo "Otomatik kurulum kapalı."
    fi
    [[ -f "$LOG" ]] && tail -n 10 "$LOG"
    ;;
  *)
    echo "Kullanım: $0 ac | kapat | durum" >&2
    exit 64
    ;;
esac
