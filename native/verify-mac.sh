#!/bin/sh
# No Ruby, Node.js, Xcode or checkout required. Run from a local copy or DMG.
set -eu
export PATH=/usr/bin:/bin:/usr/sbin:/sbin
cd "$(dirname "$0")"
echo "macOS $(sw_vers -productVersion) / $(uname -m)"
test "$(sysctl -n hw.optional.arm64)" = 1 || { echo "Apple Silicon required" >&2; exit 1; }
shasum -a 256 -c SHA256SUMS
codesign --verify --strict ./uzume
if codesign -dv ./uzume 2>&1 | grep -q 'Signature=adhoc'; then
  echo "Local ad-hoc build. No Developer ID or notarization."
else
  spctl --assess --type execute --verbose ./uzume
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/uzume-verify.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cp ./uzume "$work/uzume"
cd "$work"
./uzume new "日本語 demo"
./uzume lint "日本語 demo/deck.md" --json > manifest.json
./uzume build "日本語 demo/deck.md" -o slides
test -s slides/index.html
test -s slides/picoruby.wasm
test -s slides/fonts.css
echo "PASS new / lint / presentation"
if [ -d '/Applications/Google Chrome.app' ]; then
  ./uzume export pdf "日本語 demo/deck.md" -o output
  test -s output/deck.pdf
  echo "PASS PDF"
else
  echo "SKIP PDF (Google Chrome not installed in /Applications)"
fi
