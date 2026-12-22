#!/bin/bash
# Builds a universal Snoopy.app (arm64 + x86_64): Rust engine + Swift app + models + signature.
# Usage: ./build.sh [--install] [--icon]
set -euo pipefail
cd "$(dirname "$0")"

ROOT="$PWD"
APP="$ROOT/Snoopy.app"
BIN="$APP/Contents/MacOS/Snoopy"
RES="$APP/Contents/Resources"
ENGINE="$ROOT/engine/tinyasr"
ENGINE_LIB="$ENGINE/target/universal/release/libtinyasr.a"
SIGN_DIR="$HOME/.loomfree-signing"
KEYCHAIN="$SIGN_DIR/LoomFree.keychain-db"
KC_PASS="${SNOOPY_KC_PASS:-loomfree-sign}"
IDENTITY="LoomFree Developer"
export PATH="$HOME/.cargo/bin:$PATH"

INSTALL=0
MAKE_ICON=0
for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=1 ;;
    --icon) MAKE_ICON=1 ;;
  esac
done

# 1. Rust engine (universal static lib: arm64 + x86_64)
if [ ! -f "$ENGINE_LIB" ] || [ "${REBUILD_ENGINE:-0}" = "1" ]; then
  echo "Building tinyasr engine (arm64 + x86_64)..."
  rustup target add aarch64-apple-darwin x86_64-apple-darwin >/dev/null 2>&1 || true
  (cd "$ENGINE" && cargo build --release --features c-api --target aarch64-apple-darwin)
  (cd "$ENGINE" && cargo build --release --features c-api --target x86_64-apple-darwin)
  mkdir -p "$ENGINE/target/universal/release"
  lipo -create \
    "$ENGINE/target/aarch64-apple-darwin/release/libtinyasr.a" \
    "$ENGINE/target/x86_64-apple-darwin/release/libtinyasr.a" \
    -output "$ENGINE_LIB"
fi

# 2. Models
if [ ! -f "$ROOT/Resources/models/uz.tzf" ] || [ ! -f "$ROOT/Resources/models/silero_vad.onnx" ] || [ ! -f "$ROOT/Resources/models/tinypar.tpar" ] || [ ! -f "$ROOT/Resources/models/tinylid.bin" ]; then
  "$ROOT/scripts/fetch_models.sh"
fi

# 3. Icon
if [ "$MAKE_ICON" = "1" ] || [ ! -f "$ROOT/Resources/AppIcon.icns" ]; then
  echo "Generating icon..."
  rm -rf "$ROOT/Resources/AppIcon.iconset"
  swift "$ROOT/tools/make_icon.swift" "$ROOT/Resources/AppIcon.iconset"
  iconutil -c icns "$ROOT/Resources/AppIcon.iconset" -o "$ROOT/Resources/AppIcon.icns"
fi

# 4. Bundle
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$RES/models"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$RES/AppIcon.icns"
cp "$ROOT/Resources/models/uz.tzf" "$ROOT/Resources/models/silero_vad.onnx" "$ROOT/Resources/models/tinypar.tpar" "$ROOT/Resources/models/tinylid.bin" "$RES/models/"
mkdir -p "$RES/sounds"
cp "$ROOT"/Resources/sounds/*.wav "$RES/sounds/"

# 5. Swift app (universal)
echo "Compiling Snoopy (arm64 + x86_64)..."
compile_arch() {
  local target="$1" out="$2"
  swiftc -O -parse-as-library \
    -target "$target" \
    -import-objc-header "$ROOT/Sources/Bridging.h" \
    -I "$ENGINE/include" \
    -L "$ENGINE/target/universal/release" -ltinyasr \
    -framework AppKit -framework SwiftUI -framework AVFoundation -framework ApplicationServices \
    -o "$out" "$ROOT"/Sources/*.swift
}
compile_arch arm64-apple-macos15.0 "$APP/Contents/MacOS/Snoopy.arm64"
compile_arch x86_64-apple-macos15.0 "$APP/Contents/MacOS/Snoopy.x86_64"
lipo -create "$APP/Contents/MacOS/Snoopy.arm64" "$APP/Contents/MacOS/Snoopy.x86_64" -output "$BIN"
rm -f "$APP/Contents/MacOS/Snoopy.arm64" "$APP/Contents/MacOS/Snoopy.x86_64"

# 6. Sign (stable self-signed identity keeps TCC permissions across rebuilds)
if [ -f "$KEYCHAIN" ]; then
  security unlock-keychain -p "$KC_PASS" "$KEYCHAIN" >/dev/null
  codesign --keychain "$KEYCHAIN" --force --deep -s "$IDENTITY" "$APP"
else
  echo "Warning: $KEYCHAIN not found — using ad-hoc signing (TCC resets on every rebuild)"
  codesign --force --deep -s - "$APP"
fi

if [ "$INSTALL" = "1" ]; then
  rm -rf /Applications/Snoopy.app
  cp -R "$APP" /Applications/Snoopy.app
  echo "Installed: /Applications/Snoopy.app"
  # CLI: `snoopy transcribe <file>` (symlink to the main binary, CLI mode is selected by argv)
  CLI_LINKED=0
  for bin_dir in /opt/homebrew/bin /usr/local/bin; do
    if [ -d "$bin_dir" ] && [ -w "$bin_dir" ]; then
      ln -sf /Applications/Snoopy.app/Contents/MacOS/Snoopy "$bin_dir/snoopy"
      echo "CLI: $bin_dir/snoopy"
      CLI_LINKED=1
      break
    fi
  done
  if [ "$CLI_LINKED" = "0" ]; then
    mkdir -p "$HOME/.local/bin"
    ln -sf /Applications/Snoopy.app/Contents/MacOS/Snoopy "$HOME/.local/bin/snoopy"
    echo "CLI: $HOME/.local/bin/snoopy (PATH ga qoʻshing)"
  fi
fi
echo "Built: $APP ($(lipo -archs "$BIN" 2>/dev/null || true))"
