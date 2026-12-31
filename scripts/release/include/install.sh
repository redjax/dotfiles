#!/usr/bin/env sh
set -eu

usage() {
  cat << 'EOF'
Usage: install.sh [OPTIONS]

Render and apply these dotfiles using the bundled chezmoi binary.

Options:
  -n, --dry-run          Show what would change without writing dotfiles.
                         (chezmoi init still runs, since apply needs its config.)
      --sandbox          Copy the chezmoi source to ./sandbox (inside this
                         bundle) instead of the default source directory.
  -o, --output-dir PATH  Copy the chezmoi source to PATH instead of the default
                         source directory. Takes precedence over --sandbox.
      --replace          Move an existing, non-empty source directory aside
                         (to <dir>.bak.<timestamp>) instead of aborting.
      --install-bin      Also copy the bundled chezmoi to ~/.local/bin.
  -h, --help             Show this help and exit.

Steps:
  1. Copy ./source to the chezmoi source directory
     (default: $XDG_DATA_HOME/chezmoi, or ~/.local/share/chezmoi;
      overridden by --sandbox or -o/--output-dir).
  2. Run `chezmoi init` (generates the config; prompts for git identity)
  3. Run `chezmoi apply`  (renders and writes files into $HOME)

Note: --sandbox and -o/--output-dir only change where the source is copied.
Steps 2 and 3 still run against your home directory.
Add --dry-run to preview without writing anything.
EOF
}

DRY_RUN=0
REPLACE=0
INSTALL_BIN=0
SANDBOX=0
OUTPUT_DIR=""

while [ $# -gt 0 ]; do
  case "$1" in
    -n | --dry-run) DRY_RUN=1 ;;
    --replace) REPLACE=1 ;;
    --install-bin) INSTALL_BIN=1 ;;
    --sandbox) SANDBOX=1 ;;
    -o | --output-dir)
      if [ $# -lt 2 ] || [ -z "$2" ]; then
        echo "ERROR: $1 requires a path." >&2
        exit 2
      fi
      OUTPUT_DIR="$2"
      shift
      ;;
    --output-dir=*)
      OUTPUT_DIR="${1#--output-dir=}"
      if [ -z "$OUTPUT_DIR" ]; then
        echo "ERROR: --output-dir requires a path." >&2
        exit 2
      fi
      ;;
    -h | --help)
      usage; exit 0
      ;;
    *)
      echo "ERROR: Unknown option: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

DIR="$(cd "$(dirname "$0")" && pwd)"
CHEZMOI="$DIR/chezmoi"
BUNDLE_SOURCE="$DIR/source"
SRC_DIR="${XDG_DATA_HOME:-$HOME/.local/share}/chezmoi"

## Override the source directory for --sandbox / -o.
if [ -n "$OUTPUT_DIR" ]; then
  mkdir -p "$OUTPUT_DIR"
  SRC_DIR="$(cd "$OUTPUT_DIR" && pwd)"
elif [ "$SANDBOX" -eq 1 ]; then
  mkdir -p "$DIR/sandbox"
  SRC_DIR="$DIR/sandbox"
fi

if [ ! -d "$BUNDLE_SOURCE" ]; then
  echo "ERROR: Bundled source not found: $BUNDLE_SOURCE" >&2
  exit 1
fi

case "$SRC_DIR" in
  "$HOME" | "$BUNDLE_SOURCE" | "$BUNDLE_SOURCE"/*)
    echo "ERROR: Refusing to use $SRC_DIR as the source directory." >&2
    exit 1
    ;;
esac

chmod +x "$CHEZMOI" 2> /dev/null || true

## Downloaded binaries on macOS may carry a quarantine flag.
if [ "$(uname -s)" = "Darwin" ]; then
  xattr -d com.apple.quarantine "$CHEZMOI" 2> /dev/null || true
fi

if ! "$CHEZMOI" --version > /dev/null 2>&1; then
  echo "ERROR: The bundled chezmoi cannot run on this machine ($(uname -s) $(uname -m))." >&2
  echo "Download the bundle built for this OS and architecture." >&2
  exit 1
fi

## Place the source in the chosen directory.
if [ -d "$SRC_DIR" ] && [ -n "$(ls -A "$SRC_DIR" 2> /dev/null)" ]; then
  if [ "$REPLACE" -eq 1 ]; then
    BACKUP="$SRC_DIR.bak.$(date +%Y%m%d%H%M%S)"
    mv "$SRC_DIR" "$BACKUP"
    echo "Moved existing source to $BACKUP"
  else
    echo "ERROR: $SRC_DIR already exists and is not empty." >&2
    echo "Re-run with --replace to move it aside." >&2
    exit 1
  fi
fi

mkdir -p "$SRC_DIR"
cp -R "$BUNDLE_SOURCE/." "$SRC_DIR/"
echo "Source copied to $SRC_DIR"

## Without a terminal, prompts take their defaults instead of failing.
if [ -t 0 ]; then
  INIT_FLAGS=""
else
  INIT_FLAGS="--promptDefaults --no-tty"
fi

echo "Running chezmoi init"
# shellcheck disable=SC2086
"$CHEZMOI" init --source "$SRC_DIR" $INIT_FLAGS

echo "Running chezmoi apply"
if [ "$DRY_RUN" -eq 1 ]; then
  "$CHEZMOI" apply --source "$SRC_DIR" --dry-run --verbose
else
  "$CHEZMOI" apply --source "$SRC_DIR" --verbose
fi

if [ "$INSTALL_BIN" -eq 1 ]; then
  mkdir -p "$HOME/.local/bin"
  cp "$CHEZMOI" "$HOME/.local/bin/chezmoi"
  echo "Installed chezmoi to $HOME/.local/bin/chezmoi"
fi

echo "Done."
