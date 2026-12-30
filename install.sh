#!/usr/bin/env bash
# Install David Aydin's Bash profile (.bashrc and .bash_profile).
# Safe to re-run: existing files are backed up with a timestamp suffix,
# and identical files are left unchanged.

set -euo pipefail

REPO_OWNER="daydin14"
REPO_NAME="dotfiles"
DEFAULT_REF="master"

# Pin a branch, tag, or commit with DOTFILES_REF (preferred) or DOTFILES_VERSION.
REF="${DOTFILES_REF:-${DOTFILES_VERSION:-$DEFAULT_REF}}"
RAW_BASE="${DOTFILES_RAW_BASE:-https://raw.githubusercontent.com/${REPO_OWNER}/${REPO_NAME}/${REF}}"

TARGET_BASHRC="${HOME}/.bashrc"
TARGET_BASH_PROFILE="${HOME}/.bash_profile"

log() {
  printf '%s\n' "$*"
}

err() {
  printf 'Error: %s\n' "$*" >&2
}

have_cmd() {
  command -v "$1" >/dev/null 2>&1
}

# Portable temp directory (GNU, BSD/macOS, and Git Bash).
make_temp_dir() {
  local tmpdir
  if tmpdir="$(mktemp -d 2>/dev/null)"; then
    printf '%s\n' "$tmpdir"
    return 0
  fi
  tmpdir="$(mktemp -d "${TMPDIR:-/tmp}/dotfiles.XXXXXX")"
  printf '%s\n' "$tmpdir"
}

download_file() {
  local url="$1"
  local dest="$2"

  if have_cmd curl; then
    curl -fsSL "$url" -o "$dest"
  elif have_cmd wget; then
    wget -qO "$dest" "$url"
  else
    err "Need curl or wget to download ${url}"
    return 1
  fi
}

# Resolve the directory that contains this script when it is a real file.
# When piped (curl | bash), there is no script path, so this returns empty.
script_dir() {
  local source="${BASH_SOURCE[0]:-}"
  case "$source" in
    "" | bash | -bash | */bash | sh | -sh | */sh)
      return 0
      ;;
  esac
  if [[ -f "$source" ]]; then
    (cd "$(dirname "$source")" && pwd)
  fi
}

timestamp() {
  date +%Y%m%d-%H%M%S
}

unique_backup_path() {
  local path="$1"
  local stamp="$2"
  local candidate="${path}.${stamp}"
  local n=1

  while [[ -e "$candidate" ]]; do
    candidate="${path}.${stamp}.${n}"
    n=$((n + 1))
  done
  printf '%s\n' "$candidate"
}

backup_if_needed() {
  local path="$1"
  local stamp="$2"
  local backup

  if [[ ! -e "$path" ]]; then
    return 0
  fi
  if [[ -d "$path" ]]; then
    err "${path} is a directory; refusing to overwrite it"
    return 1
  fi

  backup="$(unique_backup_path "$path" "$stamp")"
  cp "$path" "$backup"
  log "Backed up ${path} -> ${backup}"
}

install_one() {
  local src="$1"
  local dest="$2"
  local stamp="$3"

  if [[ ! -f "$src" ]]; then
    err "Missing source file: ${src}"
    return 1
  fi
  if [[ ! -s "$src" ]]; then
    err "Source file is empty: ${src}"
    return 1
  fi

  if [[ -f "$dest" ]] && cmp -s "$src" "$dest"; then
    log "Already up to date: ${dest}"
    return 0
  fi

  backup_if_needed "$dest" "$stamp"
  cp "$src" "$dest"
  log "Installed ${dest}"
}

main() {
  local src_bashrc=""
  local src_bash_profile=""
  local local_dir=""
  local stamp
  local used_local=0

  DOTFILES_TMPDIR=""

  if [[ -z "${HOME:-}" ]]; then
    err "HOME is not set"
    exit 1
  fi
  if [[ ! -d "$HOME" ]]; then
    err "HOME directory does not exist: ${HOME}"
    exit 1
  fi

  stamp="$(timestamp)"
  local_dir="$(script_dir || true)"

  # Prefer files next to this script when running from a clone or extracted
  # archive, unless the caller asked for a specific remote ref or raw base.
  if [[ -n "$local_dir" && -f "${local_dir}/.bashrc" && -f "${local_dir}/.bash_profile" \
        && -z "${DOTFILES_REF:-}" && -z "${DOTFILES_VERSION:-}" && -z "${DOTFILES_RAW_BASE:-}" ]]; then
    used_local=1
    src_bashrc="${local_dir}/.bashrc"
    src_bash_profile="${local_dir}/.bash_profile"
    log "Installing from local files in ${local_dir}"
  else
    DOTFILES_TMPDIR="$(make_temp_dir)"
    trap 'rm -rf "${DOTFILES_TMPDIR}"' EXIT

    src_bashrc="${DOTFILES_TMPDIR}/.bashrc"
    src_bash_profile="${DOTFILES_TMPDIR}/.bash_profile"

    log "Downloading Bash profile from ${RAW_BASE}"
    download_file "${RAW_BASE}/.bashrc" "$src_bashrc"
    download_file "${RAW_BASE}/.bash_profile" "$src_bash_profile"
  fi

  install_one "$src_bashrc" "$TARGET_BASHRC" "$stamp"
  install_one "$src_bash_profile" "$TARGET_BASH_PROFILE" "$stamp"

  log ""
  log "Done."
  if [[ "$used_local" -eq 1 ]]; then
    log "Source: local checkout"
  else
    log "Source: ${RAW_BASE}"
  fi
  log "Reload your profile with:"
  log "  source ~/.bash_profile"
  log "Or open a new terminal."
}

main "$@"
