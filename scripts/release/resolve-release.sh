#!/usr/bin/env bash
set -euo pipefail

## Usage: resolve-release.sh <patch|minor|major|snapshot> [default branch]
#  Prints "tag=<tag>" and "sha=<full sha>" lines for $GITHUB_OUTPUT.
#  When the pipeline is creating a snapshot release, the script tags the
#  current tip of the default branch as snapshot-<short sha>.

KIND="${1:?Usage: resolve-release.sh <patch|minor|major|snapshot> [default branch]}"
DEFAULT_BRANCH="${2:-main}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

git fetch --tags --quiet

case "$KIND" in
  snapshot)
    SHA="$(git rev-parse --verify "origin/${DEFAULT_BRANCH}^{commit}")"
    TAG="snapshot-$(git rev-parse --short=7 "$SHA")"
    ;;
  patch | minor | major)
    SHA="$(git rev-parse HEAD)"
    TAG="v$("$SCRIPT_DIR/bump-version.sh" "$KIND")"
    ;;
  *)
    echo "ERROR: Invalid release kind: $KIND" >&2
    exit 2
    ;;
esac

if git rev-parse --verify --quiet "refs/tags/$TAG" > /dev/null; then
  echo "ERROR: Tag already exists: $TAG" >&2
  exit 1
fi

echo "tag=$TAG"
echo "sha=$SHA"
