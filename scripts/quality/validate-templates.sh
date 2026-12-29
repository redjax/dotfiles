#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd -- "$SCRIPT_DIR/../.." && pwd)"

PROFILE="${1:-linux}"

CHEZMOI_CONFIG="$REPO_ROOT/.ci/chezmoi.toml"
BASE_DATA="$REPO_ROOT/.ci/data.json"
PROFILE_DATA="$REPO_ROOT/.ci/data.${PROFILE}.json"
SOURCE_DIR="$REPO_ROOT/home"
SHELLCHECK_CONFIG="$REPO_ROOT/.shellcheckrc"
INIT_TEMPLATE="$SOURCE_DIR/.chezmoi.toml.tmpl"

## Temporary directory for rendered shell startup files and merged data.
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

CHEZMOI_DATA="$TMP_DIR/data.merged.json"

for file in "$CHEZMOI_CONFIG" "$BASE_DATA" "$PROFILE_DATA" "$SHELLCHECK_CONFIG" "$INIT_TEMPLATE"; do
  if [[ ! -f "$file" ]]; then
    echo "ERROR: Required file not found: $file" >&2
    exit 1
  fi
done

for cmd in chezmoi shellcheck zsh jq; do
  if ! command -v "$cmd" > /dev/null 2>&1; then
    echo "ERROR: Required command not found: $cmd" >&2
    exit 1
  fi
done

## Merge shared data with the profile overlay (overlay wins on conflicts).
jq -s '.[0] * .[1]' "$BASE_DATA" "$PROFILE_DATA" > "$CHEZMOI_DATA"
echo "Profile: $PROFILE"

## Counters for the shell startup file checks.
EXTRA_FILES_CHECKED=0
EXTRA_RENDER_FAILURES=0
EXTRA_SYNTAX_FAILURES=0

echo
echo "Validating chezmoi templates"
echo

## Validate every template. The init template uses prompt functions that only
#  exist during `chezmoi init`, so it is rendered with --init.
while IFS= read -r -d '' template; do
  relative_path="${template#"$REPO_ROOT"/}"

  init_args=()
  if [[ "$template" == "$INIT_TEMPLATE" ]]; then
    init_args=(--init)
  fi

  printf 'Checking: %s ' "$relative_path"

  if chezmoi \
    --source "$REPO_ROOT" \
    --config "$CHEZMOI_CONFIG" \
    execute-template \
    ${init_args[@]+"${init_args[@]}"} \
    --override-data-file "$CHEZMOI_DATA" \
    --file "$template" \
    > /dev/null; then
    echo "OK"
  else
    echo "FAILED"
    exit 1
  fi
done < <(find "$SOURCE_DIR" -type f -name '*.tmpl' -print0)

## .chezmoiignore is a template but has no .tmpl extension, so check it here.
if [[ -f "$SOURCE_DIR/.chezmoiignore" ]]; then
  printf 'Checking: %s ' "${SOURCE_DIR#"$REPO_ROOT"/}/.chezmoiignore"

  if chezmoi \
    --source "$REPO_ROOT" \
    --config "$CHEZMOI_CONFIG" \
    execute-template \
    --override-data-file "$CHEZMOI_DATA" \
    --file "$SOURCE_DIR/.chezmoiignore" \
    > /dev/null; then
    echo "OK"
  else
    echo "FAILED"
    exit 1
  fi
fi

echo
echo "All templates validated successfully."

## Shell startup files and extensionless scripts.
#  Rendered first, then syntax-checked: ShellCheck for bash, zsh -n for zsh.
#  Paths are matched with find -path against the chezmoi source directory.
BASH_PATTERNS=(
  '*/dot_bashrc*'
  '*/dot_bash_aliases*'
  '*/dot_bash_profile*'
  '*/dot_profile*'
  '*/dot_bash_loader/*'
  '*/dot_local/bin/*'
)

ZSH_PATTERNS=(
  '*/dot_zshrc*'
  '*/dot_zprofile*'
  '*/dot_zshenv*'
  '*/dot_zsh/*'
)

## Filenames skipped by the checks above.
EXCLUDES=(
  'README*'
  '*.md'
)

## Render (or copy) a file, then syntax-check it with the given shell.
#  Usage: check_shell_file <bash|zsh> <source file>
check_shell_file() {
  local shell="$1"
  local file="$2"
  local relative_path="${file#"$REPO_ROOT"/}"
  local rendered="$TMP_DIR/extra/${relative_path%.tmpl}"

  mkdir -p "$(dirname "$rendered")"

  printf 'Checking: %s (%s) ' "$relative_path" "$shell"

  if [[ "$file" == *.tmpl ]]; then
    if ! chezmoi \
      --source "$REPO_ROOT" \
      --config "$CHEZMOI_CONFIG" \
      execute-template \
      --override-data-file "$CHEZMOI_DATA" \
      --file "$file" \
      > "$rendered"; then
      echo "RENDER FAILED"
      EXTRA_RENDER_FAILURES=$((EXTRA_RENDER_FAILURES + 1))
      return 0
    fi
  else
    cp "$file" "$rendered"
  fi

  EXTRA_FILES_CHECKED=$((EXTRA_FILES_CHECKED + 1))

  if [[ "$shell" == "zsh" ]]; then
    if zsh -n "$rendered"; then
      echo "OK"
    else
      echo "SYNTAX FAILED"
      EXTRA_SYNTAX_FAILURES=$((EXTRA_SYNTAX_FAILURES + 1))
    fi
  else
    if shellcheck --rcfile="$SHELLCHECK_CONFIG" --shell=bash "$rendered"; then
      echo "OK"
    else
      echo "SHELLCHECK FAILED"
      EXTRA_SYNTAX_FAILURES=$((EXTRA_SYNTAX_FAILURES + 1))
    fi
  fi
}

## Find files matching a pattern list, then check each one.
#  Usage: check_shell_group <bash|zsh> <pattern>...
check_shell_group() {
  local shell="$1"
  shift

  local include_args=()
  local exclude_args=()
  local pattern
  local exclude
  local file

  for pattern in "$@"; do
    include_args+=(-o -path "$pattern")
  done
  include_args=("${include_args[@]:1}")

  for exclude in "${EXCLUDES[@]}"; do
    exclude_args+=(! -name "$exclude")
  done

  while IFS= read -r -d '' file; do
    check_shell_file "$shell" "$file"
  done < <(
    find "$SOURCE_DIR" -type f \( "${include_args[@]}" \) "${exclude_args[@]}" -print0
  )
}

echo
echo "Validating shell startup files"
echo

check_shell_group bash "${BASH_PATTERNS[@]}"
check_shell_group zsh "${ZSH_PATTERNS[@]}"

echo
echo "========================================"
echo "Shell startup file summary ($PROFILE)"
echo "========================================"
echo "Files checked:     $EXTRA_FILES_CHECKED"
echo "Render failures:   $EXTRA_RENDER_FAILURES"
echo "Syntax failures:   $EXTRA_SYNTAX_FAILURES"
echo "========================================"

if [[ "$EXTRA_RENDER_FAILURES" -gt 0 || "$EXTRA_SYNTAX_FAILURES" -gt 0 ]]; then
  echo "Shell startup file validation FAILED."
  exit 1
fi

echo "All shell startup files validated successfully."
