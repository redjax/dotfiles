#!/usr/bin/env bash
set -euo pipefail

## Usage: bump-version.sh <patch|minor|major>
#  Prints the next version (no "v" prefix) based on the latest vX.Y.Z tag.

BUMP="${1:?Usage: bump-version.sh <patch|minor|major>}"

git fetch --tags --quiet

LATEST="$(
  git tag --sort=-v:refname |
    grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' |
    head -n 1 || true
)"
LATEST="${LATEST:-v0.0.0}"

IFS='.' read -r MAJOR MINOR PATCH <<< "${LATEST#v}"

case "$BUMP" in
  major)
    MAJOR=$((MAJOR + 1))
    MINOR=0
    PATCH=0
    ;;
  minor)
    MINOR=$((MINOR + 1))
    PATCH=0
    ;;
  patch) PATCH=$((PATCH + 1)) ;;
  *)
    echo "ERROR: Invalid bump type: $BUMP" >&2
    exit 2
    ;;
esac

echo "Latest tag: $LATEST" >&2
echo "$MAJOR.$MINOR.$PATCH"
