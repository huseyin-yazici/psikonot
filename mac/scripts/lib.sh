#!/bin/bash
# Betiklerin ortak yardımcıları. `source scripts/lib.sh` ile kullanılır.

BUSY_FILE="$HOME/Library/Application Support/Psikonot/mesgul"
LOCAL_IDENTITY="Psikonot Yerel Imza"

# Yerel imza sertifikası anahtar zincirinde varsa onu, yoksa ad-hoc ("-") kullan.
# Kalıcı bir kimlikle imzalanan her derleme macOS'a aynı uygulama gibi görünür;
# mikrofon, sistem sesi ve takvim izinleri her güncellemede yeniden sorulmaz.
default_sign_identity() {
  if security find-certificate -c "$LOCAL_IDENTITY" >/dev/null 2>&1; then
    echo "$LOCAL_IDENTITY"
  else
    echo "-"
  fi
}

# Psikonot kayıt ya da metne çevirme yapıyor mu? (uygulamanın bıraktığı işaret dosyası)
psikonot_busy() {
  [[ -f "$BUSY_FILE" ]] || return 1
  local pid
  pid="$(awk '{print $1}' "$BUSY_FILE" 2>/dev/null)"
  # Uygulama çöktüyse işaret kalmış olabilir; işlem yaşamıyorsa meşgul sayma.
  [[ -n "$pid" ]] && kill -0 "$pid" 2>/dev/null
}

psikonot_busy_reason() {
  case "$(awk '{print $2}' "$BUSY_FILE" 2>/dev/null)" in
    kayit) echo "seans kaydediyor" ;;
    ceviri) echo "metne çeviriyor" ;;
    *) echo "meşgul" ;;
  esac
}

psikonot_running() {
  pgrep -x Psikonot >/dev/null 2>&1
}

# Uygulamayı kapatır ve kapanmasını bekler (en çok 10 sn). Meşgulken çağrılmamalı.
quit_psikonot() {
  psikonot_running || return 0
  pkill -x Psikonot 2>/dev/null || true
  for _ in $(seq 1 20); do
    psikonot_running || return 0
    sleep 0.5
  done
  pkill -9 -x Psikonot 2>/dev/null || true
}
