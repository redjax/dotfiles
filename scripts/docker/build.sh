#!/usr/bin/env bash
set -euo pipefail

THIS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT=$(realpath -m "$THIS_DIR/../..")
CONTAINERS_DIR="${REPO_ROOT}/.containers"

ORIGINAL_PATH="${PWD}"

GITHUB_USERNAME="${GITHUB_USERNAME:-}"
HOST_USER="${HOST_USER:-}"

## (optional) Oerride the Ubuntu tag set in the Dockerfile when provided
IMG_VER_TAG="${IMG_VER_TAG:-}"

function cleanup() {
  cd "${ORIGINAL_PATH}"
}

if [[ -z "${GITHUB_USERNAME}" ]]; then
  echo "[ERROR] Missing GITHUB_USERNAME" >&2

  while true; do
    read -r -p "Github username: " gh_user

    if [[ -n "${gh_user}" ]]; then
      GITHUB_USERNAME="${gh_user}"
      break
    fi

    echo "Please enter a Github username"
    echo ""
  done
fi

if [[ -z "${HOST_USER}" ]]; then
  echo "[ERROR] Missing HOST_USER" >&2

  while true; do
    read -r -p "Linux user (for Chezmoi dotfile render): " hst_user

    if [[ -n "${hst_user}" ]]; then
      HOST_USER="${hst_user}"
      break
    fi

    echo "Please enter a Linux user"
    echo ""
  done
fi

if ! command -v docker &> /dev/null; then
  echo "[ERROR] Docker is not installed" >&2
  exit 1
fi

trap cleanup EXIT
cd "${CONTAINERS_DIR}/render"

build_args=(
  --build-arg GITHUB_USERNAME="$GITHUB_USERNAME"
  --build-arg HOST_USER="$HOST_USER"
  --build-arg HOST_UID="$(id -u)"
  --build-arg HOST_GID="$(id -g)"
)

if [[ -n "${IMG_VER_TAG}" ]]; then
  build_args+=(--build-arg IMG_VER_TAG="$IMG_VER_TAG")
fi

docker build "${build_args[@]}" -t chezmoi-render .

echo "Built chezmoi-render image"
