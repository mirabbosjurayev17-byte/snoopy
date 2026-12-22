#!/bin/bash
# Builds a universal Snoopy.app, packages it as dist/Snoopy.zip and publishes a GitHub release.
# Usage: ./release.sh <version> ["release notes"] [--beta] [--no-publish]
# Example: ./release.sh 0.3.1 "Lugʻat va barqarorlik yaxshilandi"
#          ./release.sh 0.4.0-beta.1 "Sinov versiyasi" --beta
set -euo pipefail
cd "$(dirname "$0")"

VERSION=""
NOTES=""
PUBLISH=1
BETA=0
for arg in "$@"; do
  case "$arg" in
    --no-publish) PUBLISH=0 ;;
    --beta) BETA=1 ;;
    *)
      if [ -z "$VERSION" ]; then VERSION="$arg"
      elif [ -z "$NOTES" ]; then NOTES="$arg"
      fi
      ;;
  esac
done
if [ -z "$VERSION" ]; then
  echo "Usage: ./release.sh <version> [\"notes\"] [--beta] [--no-publish]" >&2
  exit 1
fi
if ! [[ "$VERSION" =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[A-Za-z0-9.]+)?$ ]]; then
  echo "Version x.y.z yoki x.y.z-beta.1 formatida boʻlishi kerak" >&2
  exit 1
fi

# 1. Bump version in Info.plist (prerelease builds use the numeric part for CFBundleVersion)
CORE="${VERSION%%-*}"
BUILD=$(( $(echo "$CORE" | cut -d. -f1) * 10000 + $(echo "$CORE" | cut -d. -f2) * 100 + $(echo "$CORE" | cut -d. -f3) ))
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" Resources/Info.plist
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" Resources/Info.plist
echo "Version: $VERSION (build $BUILD, beta=$BETA)"

# 2. Build universal app + package
./build.sh --icon
mkdir -p dist
rm -f dist/Snoopy.zip dist/Snoopy.zip.sha256
/usr/bin/ditto -c -k --keepParent Snoopy.app dist/Snoopy.zip
(cd dist && shasum -a 256 Snoopy.zip > Snoopy.zip.sha256)
SHA="$(cut -d' ' -f1 dist/Snoopy.zip.sha256)"
echo "Package: dist/Snoopy.zip ($(du -h dist/Snoopy.zip | cut -f1)) sha256=$SHA"

# 3. Commit + tag + push
git add -A
if ! git diff --cached --quiet; then
  git commit -m "release: v$VERSION"
fi
if git rev-parse -q --verify "refs/tags/v$VERSION" >/dev/null; then
  echo "Tag v$VERSION already exists" >&2
  exit 1
fi
git tag "v$VERSION"
git push origin HEAD
git push origin "v$VERSION"

# 4. Publish GitHub release
if [ "$PUBLISH" = "1" ]; then
  NOTES_FILE="$(mktemp)"
  {
    echo "## Snoopy $VERSION$([ "$BETA" = "1" ] && echo " (beta)")"
    echo
    if [ -n "$NOTES" ]; then echo "$NOTES"; echo; fi
    echo "### Oʻrnatish (Terminal — Gatekeeper ogohlantirishisiz)"
    echo '```bash'
    echo "curl -L https://github.com/mirabbosjurayev17-byte/snoopy/releases/latest/download/Snoopy.zip -o /tmp/Snoopy.zip && rm -rf /Applications/Snoopy.app && ditto -x -k /tmp/Snoopy.zip /Applications && open /Applications/Snoopy.app"
    echo '```'
    echo
    echo 'Yoki brauzerda `Snoopy.zip` ni yuklab oling, oching, `Snoopy.app` ni Applications’ga tashlang va birinchi ochishda System Settings → Privacy & Security → **Open Anyway** qiling. Keyingi yangilanishlar ilovaning oʻzidan (menu bar → «Yangilanishni tekshirish…») keladi.'
    echo
    if [ "$BETA" = "1" ]; then
      echo "**Beta:** bu sinov versiyasi. Beta kanalini Sozlamalar → Yangilanishlar → Kanal: Beta qilib tanlaganlar avtomatik oladi."
      echo
    fi
    echo "**SHA256:** \`$SHA\`"
  } > "$NOTES_FILE"
  if [ "$BETA" = "1" ]; then
    gh release create "v$VERSION" dist/Snoopy.zip dist/Snoopy.zip.sha256 \
      --title "Snoopy $VERSION beta" --notes-file "$NOTES_FILE" --prerelease
  else
    gh release create "v$VERSION" dist/Snoopy.zip dist/Snoopy.zip.sha256 \
      --title "Snoopy $VERSION" --notes-file "$NOTES_FILE"
  fi
  rm -f "$NOTES_FILE"
  echo "Published: https://github.com/mirabbosjurayev17-byte/snoopy/releases/tag/v$VERSION"
fi
