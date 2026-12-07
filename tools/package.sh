#!/bin/sh
# Build dist/WowMoney-<version>.zip with a top-level WowMoney/ folder.
set -e
cd "$(dirname "$0")/.."

VERSION=$(sed -n 's/^## Version: *//p' WowMoney/WowMoney.toc | head -1)
[ -n "$VERSION" ] || VERSION=1.0.0

mkdir -p dist
OUT="dist/WowMoney-$VERSION.zip"
rm -f "$OUT"

# Only the addon folder is shipped (tests/tools stay in the repo).
zip -r -q "$OUT" WowMoney \
  -x "WowMoney/.DS_Store" \
  -x "*/.DS_Store" \
  -x "WowMoney/tests/*" \
  -x "WowMoney/tools/*"

echo "built $OUT"
unzip -l "$OUT" | tail -n +1 | head -30
