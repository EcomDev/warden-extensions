#!/usr/bin/env bash
set -euo pipefail

# Installs or uninstalls EcomDev Warden extensions into WARDEN_HOME_DIR (~/.warden).
#
# Usage:
#   ./install.sh [options]
#
# Options:
#   --warden-home <dir>  Target Warden home directory (default: ${WARDEN_HOME_DIR:-$HOME/.warden})
#   --copy               Copy files instead of creating symlinks
#   --force              Replace existing non-managed files on install, or remove non-symlink files on uninstall
#   --dry-run            Show planned changes without modifying files
#   --uninstall          Remove files installed by this repository
#   -h, --help           Show this help message

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WARDEN_HOME="${WARDEN_HOME_DIR:-${HOME}/.warden}"
MODE="symlink"
ACTION="install"
FORCE=false
DRY_RUN=false

usage() {
  sed -n '4,15p' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 1
}

run_cmd() {
  if [[ "${DRY_RUN}" == "true" ]]; then
    printf '[dry-run] %s\n' "$*"
  else
    "$@"
  fi
}

parse_args() {
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --warden-home)
        [[ $# -ge 2 ]] || die "--warden-home requires a directory path"
        WARDEN_HOME="$2"
        shift 2
        ;;
      --warden-home=*)
        WARDEN_HOME="${1#*=}"
        shift
        ;;
      --copy)
        MODE="copy"
        shift
        ;;
      --force)
        FORCE=true
        shift
        ;;
      --dry-run)
        DRY_RUN=true
        shift
        ;;
      --uninstall)
        ACTION="uninstall"
        shift
        ;;
      -h|--help)
        usage
        exit 0
        ;;
      *)
        die "Unknown option: $1 (use --help for usage)"
        ;;
    esac
  done
}

collect_managed_files() {
  (
    cd "${REPO_DIR}"
    find commands environments -type f | sort
  )
}

install_file() {
  local rel_path="$1"
  local src="${REPO_DIR}/${rel_path}"
  local dest="${WARDEN_HOME}/${rel_path}"
  local dest_dir
  dest_dir="$(dirname "${dest}")"

  if [[ -L "${dest}" ]]; then
    local current_target
    current_target="$(readlink "${dest}")"
    if [[ "${MODE}" == "symlink" && "${current_target}" == "${src}" ]]; then
      printf '  [ok]      %s (already linked)\n' "${rel_path}"
      return 0
    fi
    if [[ "${current_target}" != "${src}" && "${FORCE}" != "true" ]]; then
      die "Refusing to overwrite existing symlink ${dest} -> ${current_target} (use --force to replace)"
    fi
    run_cmd rm -f "${dest}"
  elif [[ -e "${dest}" ]]; then
    if [[ "${MODE}" == "copy" ]] && cmp -s "${src}" "${dest}"; then
      printf '  [ok]      %s (up to date)\n' "${rel_path}"
      return 0
    fi
    if [[ "${FORCE}" != "true" ]]; then
      die "Refusing to overwrite existing file ${dest} (use --force to replace)"
    fi
    run_cmd rm -f "${dest}"
  fi

  run_cmd mkdir -p "${dest_dir}"
  if [[ "${MODE}" == "symlink" ]]; then
    run_cmd ln -s "${src}" "${dest}"
    printf '  [linked]  %s\n' "${rel_path}"
  else
    run_cmd cp "${src}" "${dest}"
    printf '  [copied]  %s\n' "${rel_path}"
  fi
}

uninstall_file() {
  local rel_path="$1"
  local src="${REPO_DIR}/${rel_path}"
  local dest="${WARDEN_HOME}/${rel_path}"

  if [[ -L "${dest}" ]]; then
    local current_target
    current_target="$(readlink "${dest}")"
    if [[ "${current_target}" == "${src}" || "${FORCE}" == "true" ]]; then
      run_cmd rm -f "${dest}"
      printf '  [removed] %s\n' "${rel_path}"
    else
      printf '  [skipped] %s (symlink points elsewhere: %s)\n' "${rel_path}" "${current_target}"
    fi
  elif [[ -f "${dest}" ]]; then
    if [[ "${FORCE}" == "true" ]] || cmp -s "${src}" "${dest}"; then
      run_cmd rm -f "${dest}"
      printf '  [removed] %s\n' "${rel_path}"
    else
      printf '  [skipped] %s (modified local file; use --force to remove)\n' "${rel_path}"
    fi
  fi
}

cleanup_empty_dirs() {
  local dir
  for dir in \
    "${WARDEN_HOME}/commands" \
    "${WARDEN_HOME}/environments/includes" \
    "${WARDEN_HOME}/environments/magento2" \
    "${WARDEN_HOME}/environments"
  do
    if [[ -d "${dir}" ]] && [[ -z "$(ls -A "${dir}")" ]]; then
      run_cmd rmdir "${dir}"
    fi
  done
}

main() {
  parse_args "$@"

  local files=() rel_path
  while IFS= read -r rel_path; do
    [[ -n "${rel_path}" ]] && files+=("${rel_path}")
  done < <(collect_managed_files)

  if [[ "${ACTION}" == "install" ]]; then
    printf 'Installing warden-extensions into %s (%s mode)...\n' "${WARDEN_HOME}" "${MODE}"
    for rel_path in "${files[@]}"; do
      install_file "${rel_path}"
    done
    printf 'Done.\n'
  else
    printf 'Uninstalling warden-extensions from %s...\n' "${WARDEN_HOME}"
    for rel_path in "${files[@]}"; do
      uninstall_file "${rel_path}"
    done
    cleanup_empty_dirs
    printf 'Done.\n'
  fi
}

main "$@"
