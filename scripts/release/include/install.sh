#!/usr/bin/env sh
set -eu

usage() {
  cat << 'EOF'
Usage: install.sh [OPTIONS]

Render and apply these dotfiles using the bundled chezmoi binary.

Options:
  -n, --dry-run          Show what would change without writing dotfiles.
                         (chezmoi init still runs, since apply needs its config.)
      --sandbox          Render everything into ./sandbox for inspection.
  -o, --output-dir PATH  Same as --sandbox, but render into given PATH instead of ./sandbox.
      --replace          Move an existing, non-empty directory aside
                         (to <dir>.bak.<timestamp>) instead of aborting.
      --install-bin      Also copy the bundled chezmoi to ~/.local/bin (installs Chezmoi).
  -h, --help             Show this help and exit.

Default steps (install):
  1. Copy ./source to the chezmoi source directory
     ($XDG_DATA_HOME/chezmoi, default ~/.local/share/chezmoi).
  2. Run `chezmoi init` (generates the config; prompts for git identity)
  3. Run `chezmoi apply`  (renders and writes files into $HOME)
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
      usage
      exit 0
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

## Without a terminal, prompts take their defaults instead of failing.
if [ -t 0 ]; then
  INIT_FLAGS=""
else
  INIT_FLAGS="--promptDefaults --no-tty"
fi

## Move a non-empty directory aside (with --replace) or abort.
ensure_empty_dir() {
  _dir="$1"
  _hint="$2"
  if [ -d "$_dir" ] && [ -n "$(ls -A "$_dir" 2> /dev/null)" ]; then
    if [ "$REPLACE" -eq 1 ]; then
      _backup="$_dir.bak.$(date +%Y%m%d%H%M%S)"
      mv "$_dir" "$_backup"
      echo "Moved existing directory to $_backup"
    else
      echo "ERROR: $_dir already exists and is not empty." >&2
      echo "$_hint" >&2
      exit 1
    fi
  fi
  mkdir -p "$_dir"
}

install_bin() {
  mkdir -p "$HOME/.local/bin"
  cp "$CHEZMOI" "$HOME/.local/bin/chezmoi"
  echo "Installed chezmoi to $HOME/.local/bin/chezmoi"
}

## Sandbox / output-dir mode: render only, nothing is installed or executed.
if [ "$SANDBOX" -eq 1 ] || [ -n "$OUTPUT_DIR" ]; then
  if [ -z "$OUTPUT_DIR" ]; then
    OUTPUT_DIR="$DIR/sandbox"
  fi

  mkdir -p "$OUTPUT_DIR"
  OUT="$(cd "$OUTPUT_DIR" && pwd)"
  HOME_OUT="$OUT/home"
  SCRIPTS_OUT="$OUT/scripts"

  case "$OUT" in
    "$HOME" | "$SRC_DIR" | "$SRC_DIR"/* | "$BUNDLE_SOURCE" | "$BUNDLE_SOURCE"/*)
      echo "ERROR: Refusing to render into $OUT." >&2
      exit 1
      ;;
  esac

  ensure_empty_dir "$OUT" "Re-run with --replace to move it aside, or choose another path."

  TMP_DIR="$(mktemp -d)"
  trap 'rm -rf "$TMP_DIR"' EXIT INT TERM

  cz() {
    "$CHEZMOI" \
      --source "$BUNDLE_SOURCE" \
      --config "$TMP_DIR/chezmoi.toml" \
      --persistent-state "$TMP_DIR/state.boltdb" \
      --no-pager \
      "$@"
  }

  echo "Running chezmoi init (temporary config)"
  # shellcheck disable=SC2086
  cz init $INIT_FLAGS

  if [ "$DRY_RUN" -eq 1 ]; then
    echo "Running chezmoi apply --dry-run (destination: $HOME_OUT)"
    cz --destination "$HOME_OUT" apply --exclude=scripts --dry-run --verbose
  else
    mkdir -p "$HOME_OUT" "$SCRIPTS_OUT"

    echo "Rendering files into $HOME_OUT"
    cz --destination "$HOME_OUT" apply --exclude=scripts --verbose

    echo "Rendering run_* scripts into $SCRIPTS_OUT (not executed)"
    find "$BUNDLE_SOURCE" -type f -name 'run_*' | while IFS= read -r f; do
      rel="${f#"$BUNDLE_SOURCE"/}"
      case "$rel" in
        *.tmpl)
          dest="$SCRIPTS_OUT/${rel%.tmpl}"
          mkdir -p "$(dirname "$dest")"
          if ! cz execute-template < "$f" > "$dest"; then
            echo "WARNING: Failed to render $rel" >&2
            rm -f "$dest"
          fi
          ;;
        *)
          dest="$SCRIPTS_OUT/$rel"
          mkdir -p "$(dirname "$dest")"
          cp "$f" "$dest"
          ;;
      esac
    done

    echo "Rendered files:   $HOME_OUT"
    echo "Rendered scripts: $SCRIPTS_OUT"
    echo
    echo "Contents of $OUT:"
    ls -la "$OUT"
  fi

  if [ "$INSTALL_BIN" -eq 1 ]; then
    install_bin
  fi

  echo "Done."
  exit 0
fi

## Default mode: copy the source to the chezmoi source directory and apply.
ensure_empty_dir "$SRC_DIR" "Re-run with --replace to move it aside."
cp -R "$BUNDLE_SOURCE/." "$SRC_DIR/"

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
  install_bin
fi

echo "Done."
