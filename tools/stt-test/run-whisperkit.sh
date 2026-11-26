#!/bin/bash
# Cihaz üzerinde Whisper (WhisperKit) ile Türkçe metne çevirme testi.
#
#   tools/stt-test/run-whisperkit.sh              # Yelda sesiyle örnek kayıt üretip dener
#   tools/stt-test/run-whisperkit.sh kayit.wav dogru-metin.txt
#
# Gerekenler: brew install whisperkit-cli. Model ilk çalıştırmada
# ~/Library/Caches/psikonot-whisper altına iner (627 MB).
set -euo pipefail
cd "$(dirname "$0")"

MODEL="${MODEL:-large-v3-v20240930_626MB}"
MODELS_DIR="$HOME/Library/Caches/psikonot-whisper"
WORK="$(mktemp -d)"

transcribe() {
  whisperkit-cli transcribe --model "$MODEL" \
    --download-model-path "$MODELS_DIR" --download-tokenizer-path "$MODELS_DIR" \
    --language tr --use-prefill-prompt --audio-path "$1" 2>/dev/null
}

if [[ $# -eq 2 ]]; then
  transcribe "$1" > "$WORK/cikti.txt"
  python3 -I score.py "$2" "$WORK/cikti.txt"
  exit 0
fi

for channel in terapist danisan; do
  say -v Yelda -r 175 -f "$channel.txt" -o "$WORK/$channel.aiff"
  afconvert -f WAVE -d LEI16@16000 -c 1 "$WORK/$channel.aiff" "$WORK/$channel.wav"
  echo "## $channel"
  transcribe "$WORK/$channel.wav" > "$WORK/$channel-cikti.txt"
  python3 -I score.py "$channel.txt" "$WORK/$channel-cikti.txt"
done
