#!/bin/sh
# Bundle the DSH web plugin for backup / another machine.
set -e
cd "$(dirname "$0")/.."
mkdir -p dist
OUT="dist/WowMoney-web-1.0.1.zip"
rm -f "$OUT"
zip -r -q "$OUT" dsh-plugin \
  -x "dsh-plugin/.DS_Store" \
  -x "*/.DS_Store" \
  -x "dsh-plugin/node_modules/*"
echo "built $OUT"
unzip -l "$OUT" | tail -20
