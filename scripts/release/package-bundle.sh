#!/usr/bin/env bash
set -euo pipefail

## Usage: package-bundle.sh <tag> <os> <arch> <chezmoi binary> <output dir>
#  Builds dotfiles-<os>-<arch>-<tag>.{tar.gz,zip} in <output dir>.

TAG="${1:?tag required (e.g. v1.2.3 or snapshot-abc1234)}"
OS="${2:?os required}"
ARCH="${3:?arch required}"
BIN="${4:?chezmoi binary path required}"
OUT="${5:?output directory required}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"
INCLUDE_DIR="$SCRIPT_DIR/include"

if [[ ! -f "$INCLUDE_DIR/install.sh" ]]; then
  echo "ERROR: Missing $INCLUDE_DIR/install.sh" >&2
  exit 1
fi

NAME="dotfiles-${OS}-${ARCH}-${TAG}"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
STAGE="$WORK/$NAME"

mkdir -p "$STAGE/source" "$OUT"
OUT="$(cd "$OUT" && pwd)"

cp -R "$REPO_ROOT/home/." "$STAGE/source/"
cp -R "$INCLUDE_DIR/." "$STAGE/"
cp "$BIN" "$STAGE/chezmoi"
chmod +x "$STAGE/chezmoi" "$STAGE/install.sh"

## Version metadata
COMMIT="$(git -C "$REPO_ROOT" rev-parse HEAD 2> /dev/null || echo unknown)"
REPO_SLUG="${GITHUB_REPOSITORY:-redjax/dotfiles}"

cat > "$STAGE/VERSION" << EOF
version: ${TAG}
commit: ${COMMIT}
os: ${OS}
arch: ${ARCH}
EOF

if [[ "$TAG" =~ ^v[0-9] ]]; then
  VERSION_STRING="[${TAG}](https://github.com/${REPO_SLUG}/releases/tag/${TAG})"
elif [[ "$COMMIT" != "unknown" ]]; then
  VERSION_STRING="[${TAG}](https://github.com/${REPO_SLUG}/commit/${COMMIT})"
else
  VERSION_STRING="${TAG}"
fi

README="$STAGE/README.md"
if [[ -f "$README" ]]; then
  sed "s|{{VERSION}}|${VERSION_STRING}|g" "$README" > "$README.tmp"
  mv "$README.tmp" "$README"
fi

(
  cd "$WORK"
  tar -czf "$OUT/$NAME.tar.gz" "$NAME"
  zip -rq "$OUT/$NAME.zip" "$NAME"
)

ls -lh "$OUT/$NAME".*
