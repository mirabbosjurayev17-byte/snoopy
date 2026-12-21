#!/bin/bash
# Syncs engine/tinyasr with the fork's main branch (source only, models are fetched separately).
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT="$PWD"
REPO="${TINYASR_REPO:-https://github.com/mirabbosjurayev17-byte/tinyasr}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Cloning $REPO (sparse)..."
git clone --filter=blob:none --no-checkout --depth 1 "$REPO" "$TMP/src" >/dev/null 2>&1
(
  cd "$TMP/src"
  git sparse-checkout init --no-cone
  git sparse-checkout set '/Cargo.toml' '/src/' '/include/' '/LICENSE' '/README.md'
  git checkout main >/dev/null 2>&1
)
REV="$(git -C "$TMP/src" rev-parse --short HEAD)"
rm -rf "$ROOT/engine/tinyasr"
mkdir -p "$ROOT/engine/tinyasr"
cp -R "$TMP/src/src" "$TMP/src/include" "$TMP/src/Cargo.toml" "$TMP/src/LICENSE" "$TMP/src/README.md" "$ROOT/engine/tinyasr/"
echo "$REV" > "$ROOT/engine/tinyasr/VERSION"
echo "Synced tinyasr @ $REV"

export PATH="$HOME/.cargo/bin:$PATH"
(cd "$ROOT/engine/tinyasr" && cargo build --release --features c-api)
echo "Built engine/tinyasr/target/release/libtinyasr.a"
