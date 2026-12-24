#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat << EOF
Usage: $0 [--fix]

Lint all tracked Markdown files with markdownlint-cli2.

Options:
  --fix       Apply automatic fixes where possible
  -h, --help  Show this help message
EOF
  exit "${1:-1}"
}

FIX=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --fix)
      FIX=1
      shift
      ;;
    -h | --help)
      usage 0
      ;;
    *)
      echo "[ERROR] Unknown argument: $1" >&2
      usage
      ;;
  esac
done

if ! command -v markdownlint-cli2 &> /dev/null; then
  echo "[ERROR] Required command not found: markdownlint-cli2" >&2
  exit 1
fi

cd "$(git rev-parse --show-toplevel)"

mapfile -d '' -t files < <(git ls-files -z -- '*.md')

if [[ ${#files[@]} -eq 0 ]]; then
  echo "No Markdown files found."
  exit 0
fi

echo "Linting ${#files[@]} Markdown file(s)"

args=()
if [[ $FIX -eq 1 ]]; then
  args+=(--fix)
fi

markdownlint-cli2 "${args[@]}" "${files[@]}"
