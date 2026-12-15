#!/usr/bin/env bash
# Zip addon/Auctioniser into <out-dir>/Auctioniser-<version>.zip and write latest.json,
# which the site reads to show the download link. Skips quietly if the addon doesn't exist yet.
set -euo pipefail

OUT_DIR="${1:?usage: package-addon.sh <out-dir>}"
ADDON_DIR="addon/Auctioniser"
TOC="$ADDON_DIR/Auctioniser.toc"

if [[ ! -f "$TOC" ]]; then
  echo "No addon at $TOC yet; skipping packaging."
  exit 0
fi

VERSION="$(sed -n 's/^## Version:[[:space:]]*//p' "$TOC" | tr -d '\r' | head -n1)"
if [[ -z "$VERSION" ]]; then
  echo "No '## Version:' line in $TOC" >&2
  exit 1
fi

mkdir -p "$OUT_DIR"
FILE="Auctioniser-$VERSION.zip"
OUT_ABS="$(cd "$OUT_DIR" && pwd)"
(cd addon && zip -qr "$OUT_ABS/$FILE" Auctioniser -x '*/.*')
printf '{ "version": "%s", "file": "%s" }\n' "$VERSION" "$FILE" > "$OUT_DIR/latest.json"
echo "Packaged $FILE"
