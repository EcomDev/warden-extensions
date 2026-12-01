#!/usr/bin/env bash
set -euo pipefail

# Automated tests for warden-extensions installer, uninstaller, custom commands,
# and real Warden docker compose integration.
#
# Usage:
#   ./tests/test-extension.sh [warden_bin]

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WARDEN_BIN_UNDER_TEST="${1:-${WARDEN_BIN:-$(command -v warden || echo /opt/warden/bin/warden)}}"

TMP_ROOT="$(mktemp -d)"
cleanup() {
  rm -rf "${TMP_ROOT}"
}
trap cleanup EXIT

log_section() {
  printf '\n=== %s ===\n' "$1"
}

pass() {
  printf '  [PASS] %s\n' "$1"
}

fail() {
  printf '::error::%s\n' "$1" >&2
  exit 1
}

assert_contains() {
  local description="$1" haystack="$2" needle="$3"
  if ! grep -Fq -- "${needle}" <<< "${haystack}"; then
    printf '%s\n' "${haystack}" >&2
    fail "${description}: expected output to contain '${needle}'"
  fi
  pass "${description}"
}

assert_not_contains() {
  local description="$1" haystack="$2" needle="$3"
  if grep -Fq -- "${needle}" <<< "${haystack}"; then
    printf '%s\n' "${haystack}" >&2
    fail "${description}: expected output NOT to contain '${needle}'"
  fi
  pass "${description}"
}

test_bash_syntax() {
  log_section "Checking Bash syntax"
  local files=() file
  while IFS= read -r file; do
    files+=("${file}")
  done < <(find "${REPO_DIR}" -maxdepth 3 \( -name '*.sh' -o -name '*.cmd' -o -name '*.help' \) | sort)

  bash -n "${files[@]}"
  pass "bash -n passed for ${#files[@]} files"
}

test_installer() {
  log_section "Testing install.sh and uninstall.sh"
  local home_dir="${TMP_ROOT}/warden-home-install"
  mkdir -p "${home_dir}/environments/includes"
  printf '# user override\n' > "${home_dir}/environments/includes/nginx.base.yml"

  "${REPO_DIR}/install.sh" --warden-home "${home_dir}" >/dev/null
  [[ -L "${home_dir}/commands/env.cmd" ]] || fail "commands/env.cmd symlink missing"
  [[ -L "${home_dir}/commands/tideways.cmd" ]] || fail "commands/tideways.cmd symlink missing"
  [[ -L "${home_dir}/environments/includes/tideways.base.yml" ]] || fail "tideways.base.yml symlink missing"
  [[ -f "${home_dir}/environments/includes/nginx.base.yml" && ! -L "${home_dir}/environments/includes/nginx.base.yml" ]] \
    || fail "existing user nginx.base.yml was overwritten"
  pass "symlink install created links and preserved user files"

  # Idempotent re-run
  "${REPO_DIR}/install.sh" --warden-home "${home_dir}" >/dev/null
  pass "idempotent re-install succeeded"

  # Conflict protection
  rm -f "${home_dir}/commands/tideways.cmd"
  printf '# custom local command\n' > "${home_dir}/commands/tideways.cmd"
  if "${REPO_DIR}/install.sh" --warden-home "${home_dir}" >/dev/null 2>&1; then
    fail "installer should have refused to overwrite conflicting local file without --force"
  fi
  pass "refused to overwrite conflicting file without --force"

  # Force overwrite
  "${REPO_DIR}/install.sh" --warden-home "${home_dir}" --force >/dev/null
  [[ -L "${home_dir}/commands/tideways.cmd" ]] || fail "--force did not replace conflicting file"
  pass "--force replaced conflicting file"

  # Uninstall removes only managed symlinks and keeps user files
  "${REPO_DIR}/uninstall.sh" --warden-home "${home_dir}" >/dev/null
  [[ ! -e "${home_dir}/commands/env.cmd" ]] || fail "uninstall left commands/env.cmd behind"
  [[ ! -e "${home_dir}/environments/includes/tideways.base.yml" ]] || fail "uninstall left tideways.base.yml behind"
  [[ -f "${home_dir}/environments/includes/nginx.base.yml" ]] || fail "uninstall removed user nginx.base.yml"
  pass "uninstall removed managed files and preserved user files"

  # Copy mode + uninstall
  local copy_home="${TMP_ROOT}/warden-home-copy"
  "${REPO_DIR}/install.sh" --warden-home "${copy_home}" --copy >/dev/null
  [[ -f "${copy_home}/commands/env.cmd" && ! -L "${copy_home}/commands/env.cmd" ]] || fail "--copy did not copy file"
  "${REPO_DIR}/uninstall.sh" --warden-home "${copy_home}" >/dev/null
  [[ ! -e "${copy_home}/commands/env.cmd" ]] || fail "uninstall did not remove unmodified copied file"
  pass "--copy install and uninstall succeeded"
}

run_warden_config() {
  local warden_home="$1" project_dir="$2"
  (
    cd "${project_dir}"
    WARDEN_HOME_DIR="${warden_home}" "${WARDEN_BIN_UNDER_TEST}" env config
  )
}

test_warden_integration() {
  log_section "Testing Warden integration (${WARDEN_BIN_UNDER_TEST})"
  if [[ ! -x "${WARDEN_BIN_UNDER_TEST}" ]]; then
    fail "Warden binary not found or not executable at '${WARDEN_BIN_UNDER_TEST}'"
  fi

  local warden_home="${TMP_ROOT}/warden-home-e2e"
  local project_dir="${TMP_ROOT}/project-m2"
  mkdir -p "${warden_home}/ssl/rootca/certs" "${project_dir}"

  "${REPO_DIR}/install.sh" --warden-home "${warden_home}" >/dev/null

  # 1. Default project without WARDEN_TIDEWAYS
  cat > "${project_dir}/.env" <<'EOF'
WARDEN_ENV_NAME=testm2
WARDEN_ENV_TYPE=magento2
WARDEN_WEB_ROOT=
TRAEFIK_DOMAIN=testm2.test
TRAEFIK_SUBDOMAIN=app
PHP_VERSION=8.4
NGINX_VERSION=1.31
EOF

  local config_default
  config_default="$(run_warden_config "${warden_home}" "${project_dir}")"
  assert_contains "default keeps wardenenv nginx" "${config_default}" "wardenenv/nginx:1.31"
  assert_not_contains "default omits php-tideways" "${config_default}" "php-tideways:"
  assert_not_contains "default omits tideways-daemon" "${config_default}" "tideways-daemon:"

  # 2. WARDEN_TIDEWAYS=1 enables php-tideways, tideways-daemon, and APM nginx
  cat >> "${project_dir}/.env" <<'EOF'
WARDEN_TIDEWAYS=1
TIDEWAYS_APIKEY=test-api-key
NGINX_APM=tideways
EOF

  local config_tideways
  config_tideways="$(run_warden_config "${warden_home}" "${project_dir}")"
  assert_contains "WARDEN_TIDEWAYS=1 adds php-tideways image" "${config_tideways}" "ghcr.io/ecomdev/warden-extra-images/php-fpm:8.4-magento2-tideways"
  assert_contains "WARDEN_TIDEWAYS=1 passes TIDEWAYS_APIKEY" "${config_tideways}" "TIDEWAYS_APIKEY: test-api-key"
  assert_contains "WARDEN_TIDEWAYS=1 adds tideways-daemon" "${config_tideways}" "ghcr.io/tideways/daemon:latest"
  assert_contains "WARDEN_TIDEWAYS=1 switches nginx to extra image" "${config_tideways}" "ghcr.io/ecomdev/warden-extra-images/nginx:1.31"
  assert_contains "WARDEN_TIDEWAYS=1 passes NGINX_APM" "${config_tideways}" "NGINX_APM: tideways"

  # 3. WARDEN_NGINX_APM=1 alone switches nginx without adding php-tideways
  cat > "${project_dir}/.env" <<'EOF'
WARDEN_ENV_NAME=testm2
WARDEN_ENV_TYPE=magento2
WARDEN_WEB_ROOT=
TRAEFIK_DOMAIN=testm2.test
TRAEFIK_SUBDOMAIN=app
PHP_VERSION=8.4
NGINX_VERSION=1.30
WARDEN_NGINX_APM=1
NGINX_APM=spx
EOF

  local config_nginx_apm
  config_nginx_apm="$(run_warden_config "${warden_home}" "${project_dir}")"
  assert_contains "WARDEN_NGINX_APM=1 switches nginx to extra image" "${config_nginx_apm}" "ghcr.io/ecomdev/warden-extra-images/nginx:1.30"
  assert_contains "WARDEN_NGINX_APM=1 passes NGINX_APM=spx" "${config_nginx_apm}" "NGINX_APM: spx"
  assert_not_contains "WARDEN_NGINX_APM=1 omits php-tideways" "${config_nginx_apm}" "php-tideways:"

  # 4. WARDEN_TRAEFIK_V3=1, WARDEN_EXTRA_IMAGE_REPOSITORY, and TIDEWAYS_CLI_TOKEN from ~/.warden/.env and .env.local
  cat > "${warden_home}/.env" <<'EOF'
WARDEN_TRAEFIK_V3=1
WARDEN_EXTRA_IMAGE_REPOSITORY=ghcr.io/custom/warden-extra-images
TIDEWAYS_CLI_TOKEN=global-cli-token
EOF
  printf 'WARDEN_TIDEWAYS=1\n' >> "${project_dir}/.env"

  local config_global
  config_global="$(run_warden_config "${warden_home}" "${project_dir}")"
  assert_contains "global WARDEN_EXTRA_IMAGE_REPOSITORY overrides php-tideways" "${config_global}" "ghcr.io/custom/warden-extra-images/php-fpm:8.4-magento2-tideways"
  assert_contains "global WARDEN_EXTRA_IMAGE_REPOSITORY overrides nginx" "${config_global}" "ghcr.io/custom/warden-extra-images/nginx:1.30"
  assert_contains "global TIDEWAYS_CLI_TOKEN passed from ~/.warden/.env" "${config_global}" "TIDEWAYS_CLI_TOKEN: global-cli-token"
  assert_contains "WARDEN_TRAEFIK_V3=1 applies HostRegexp rule" "${config_global}" 'HostRegexp(`.+\.testm2.test`) || Host(`testm2.test`)'

  cat > "${project_dir}/.env.local" <<'EOF'
TIDEWAYS_CLI_TOKEN=local-override-token
TIDEWAYS_APIKEY=local-secret-apikey
EOF

  local config_local
  config_local="$(run_warden_config "${warden_home}" "${project_dir}")"
  assert_contains ".env.local overrides TIDEWAYS_CLI_TOKEN" "${config_local}" "TIDEWAYS_CLI_TOKEN: local-override-token"
  assert_contains ".env.local provides TIDEWAYS_APIKEY" "${config_local}" "TIDEWAYS_APIKEY: local-secret-apikey"

  # 5. Help menus for all installed commands
  local cmd help_output
  help_output="$(cd "${project_dir}" && WARDEN_HOME_DIR="${warden_home}" "${WARDEN_BIN_UNDER_TEST}" env --help 2>&1 || true)"
  assert_contains "help menu for 'warden env --help'" "${help_output}" "Commands:"

  for cmd in tideways magento composer mr varnishadm varnishlog; do
    help_output="$(cd "${project_dir}" && WARDEN_HOME_DIR="${warden_home}" "${WARDEN_BIN_UNDER_TEST}" "${cmd}" --help 2>&1 || true)"
    assert_contains "help menu for 'warden ${cmd} --help'" "${help_output}" "Usage:"
  done
}

main() {
  test_bash_syntax
  test_installer
  test_warden_integration
  printf '\nAll tests passed.\n'
}

main
