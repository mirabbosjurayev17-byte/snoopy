#!/bin/bash
# Downloads the tinyasr models Snoopy needs (Uzbek + English, Silero VAD, tinypar) from the fork.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p Resources/models
cd Resources/models

BASE="${TINYASR_MODELS_BASE:-https://raw.githubusercontent.com/mirabbosjurayev17-byte/tinyasr/main/models}"

for f in uz.tzf.gz silero_vad.onnx.gz tinypar.tpar.gz tinylid.bin.gz; do
  if [ ! -f "$f" ]; then
    echo "Downloading $f ..."
    curl -fL --retry 3 --retry-delay 2 -o "$f" "$BASE/$f"
  fi
done

for f in uz.tzf silero_vad.onnx tinypar.tpar tinylid.bin; do
  if [ ! -f "$f" ]; then
    echo "Unpacking $f ..."
    gunzip -k "$f.gz"
  fi
done

ls -lh uz.tzf silero_vad.onnx tinypar.tpar tinylid.bin
