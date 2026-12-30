#!/bin/bash
# Runs Snoopy's automated tests: pure logic (normalizer, dictionary rules, smart text,
# release parsing, journal recovery, history) + engine long-audio session test + UI smoke.
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "== Logic tests =="
swiftc -O \
  Sources/TextNormalizer.swift Sources/Dictionary.swift Sources/SmartText.swift \
  Sources/PowerSource.swift Sources/ReleaseInfo.swift Sources/TranscriptStore.swift \
  Tests/logic/main.swift -o "$TMP/logic_tests"
"$TMP/logic_tests"

echo "== Engine long-audio test =="
if [ ! -f "$ROOT/engine/tinyasr/target/universal/release/libtinyasr.a" ]; then
  echo "Engine library missing — run ./build.sh first" >&2
  exit 1
fi
if say -v Daniel -o "$TMP/speech.aiff" \
  "Snoopy is a local dictation tool for macOS. It saves every word while you speak, so nothing is lost." 2>/dev/null \
  && afconvert -f WAVE -d LEI16@16000 -c 1 "$TMP/speech.aiff" "$TMP/speech.wav" 2>/dev/null; then
  swiftc -O -import-objc-header Sources/Bridging.h \
    -I engine/tinyasr/include -L engine/tinyasr/target/universal/release -ltinyasr \
    Tests/engine/main.swift -o "$TMP/engine_test"
  "$TMP/engine_test" "$ROOT/Resources/models" "$TMP/speech.wav" 45
else
  echo "SKIP engine test (say/afconvert unavailable on this machine)"
fi

echo "== UI smoke =="
if [ -x "$ROOT/Snoopy.app/Contents/MacOS/Snoopy" ]; then
  "$ROOT/Tests/ui_smoke.sh"
else
  echo "SKIP UI smoke (Snoopy.app not built)"
fi

echo "ALL TESTS PASSED"
