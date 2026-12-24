#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat << EOF
Usage: $0 [--fix]

Check formatting of all tracked KDL files with kdlfmt.

Options:
  --fix       Format files in place instead of only checking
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

if ! command -v kdlfmt &> /dev/null; then
  echo "[ERROR] Required command not found: kdlfmt" >&2
  exit 1
fi

cd "$(git rev-parse --show-toplevel)"

mapfile -d '' -t files < <(git ls-files -z -- '*.kdl')

if [[ ${#files[@]} -eq 0 ]]; then
  echo "No KDL files found."
  exit 0
fi

if [[ $FIX -eq 1 ]]; then
  echo "Formatting ${#files[@]} KDL file(s)"
  kdlfmt format "${files[@]}"
else
  echo "Checking ${#files[@]} KDL file(s)"
  kdlfmt check "${files[@]}"
fi
