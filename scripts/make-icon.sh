#!/usr/bin/env bash
# Régénère Resources/AppIcon.icns (et docs/icon.png) à partir de scripts/make-icon.swift.
set -euo pipefail
cd "$(dirname "$0")/.."

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

swift scripts/make-icon.swift "$TMP/icon_1024.png"

SET="$TMP/AppIcon.iconset"
mkdir -p "$SET"
for s in 16 32 128 256 512; do
  sips -z $s $s "$TMP/icon_1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  d=$((s * 2))
  sips -z $d $d "$TMP/icon_1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done

iconutil -c icns "$SET" -o Resources/AppIcon.icns
mkdir -p docs
sips -z 256 256 "$TMP/icon_1024.png" --out docs/icon.png >/dev/null
echo "OK : Resources/AppIcon.icns, docs/icon.png"
