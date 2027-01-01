#!/bin/sh
# Run from phase0/. No system installation.
set -eu
mkdir -p tmp
if [ "${1:-}" != "--spinel-only" ]; then
  npm ci --no-fund --no-audit --ignore-scripts
fi
if [ -n "${SPINEL:-}" ]; then
  "$SPINEL" --version
  exit 0
fi
rev=a3b6d01144c6698473e4998a52c2ac44b343a75a
if [ ! -d tmp/spinel/.git ]; then
  git init -q tmp/spinel
fi
cd tmp/spinel
if ! git rev-parse --verify HEAD >/dev/null 2>&1; then
  git fetch --depth=1 https://github.com/matz/spinel.git "$rev"
  git checkout --detach FETCH_HEAD
fi
test "$(git rev-parse HEAD)" = "$rev" || { echo 'Unexpected Spinel revision' >&2; exit 1; }
make deps
make -j4
