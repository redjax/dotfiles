#!/usr/bin/env bash
set -euo pipefail

## Usage: download-chezmoi.sh <version> <os> <arch> <dest dir>
#  Example: download-chezmoi.sh v2.75.0 darwin arm64 build/chezmoi
#  Leaves the binary at <dest dir>/chezmoi.

VERSION="${1:?version required (e.g. v2.75.0)}"
OS="${2:?os required (linux|darwin)}"
ARCH="${3:?arch required (amd64|arm64)}"
DEST="${4:?destination directory required}"

ARCHIVE="chezmoi_${VERSION#v}_${OS}_${ARCH}.tar.gz"
URL="https://github.com/twpayne/chezmoi/releases/download/${VERSION}/${ARCHIVE}"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "Downloading $URL"

curl \
  --fail \
  --location \
  --show-error \
  --retry 5 \
  --retry-delay 2 \
  --retry-all-errors \
  --connect-timeout 15 \
  --max-time 120 \
  --output "$TMP/$ARCHIVE" \
  "$URL"

mkdir -p "$DEST"
tar --extract --gzip --file "$TMP/$ARCHIVE" --directory "$DEST" chezmoi
chmod +x "$DEST/chezmoi"

echo "Saved $DEST/chezmoi"
