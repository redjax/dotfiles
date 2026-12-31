#!/usr/bin/env sh
set -eu

usage() {
  cat << 'EOF'
Usage: install.sh [OPTIONS]

Render and apply these dotfiles using the bundled chezmoi binary.

Options:
  -n, --dry-run      Show what would change without writing dotfiles.
                     (chezmoi init still runs, since apply needs its config.)
      --replace      Move an existing chezmoi source directory aside
                     (to <dir>.bak.<timestamp>) instead of aborting.
      --install-bin  Also copy the bundled chezmoi to ~/.local/bin.
  -h, --help         Show this help and exit.

Steps:
  1. Copy ./source to the chezmoi source directory
     ($XDG_DATA_HOME/chezmoi, default ~/.local/share/chezmoi).
  2. Run `chezmoi init` (generates the config; prompts for git identity)
  3. Run `chezmoi apply`  (renders and writes files into $HOME)
EOF
}

DRY_RUN=0
REPLACE=0
INSTALL_BIN=0

while [ $# -gt 0 ]; do
  case "$1" in
    -n | --dry-run) DRY_RUN=1 ;;
    --replace) REPLACE=1 ;;
    --install-bin) INSTALL_BIN=1 ;;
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

if [ ! -d "$BUNDLE_SOURCE" ]; then
  echo "ERROR: Bundled source not found: $BUNDLE_SOURCE" >&2
  exit 1
fi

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

## Place the source where chezmoi expects it.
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
