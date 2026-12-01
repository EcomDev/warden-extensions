#!/usr/bin/env bash
[[ ! ${WARDEN_DIR} ]] && >&2 echo -e "\033[31mThis script is not intended to be run directly!\033[0m" && exit 1

## Wrap appendEnvPartialIfExists so extension partials (WARDEN_TIDEWAYS, WARDEN_NGINX_APM,
## WARDEN_TRAEFIK_V3) are loaded cleanly alongside Warden's built-in env command without
## duplicating or diverging from upstream env.cmd.
eval "orig_$(declare -f appendEnvPartialIfExists)"

function appendEnvPartialIfExists () {
  orig_appendEnvPartialIfExists "$@"

  case "${1}" in
    networks)
      export WARDEN_EXTRA_IMAGE_REPOSITORY="${WARDEN_EXTRA_IMAGE_REPOSITORY:-ghcr.io/ecomdev/warden-extra-images}"
      export WARDEN_TIDEWAYS_DAEMON_IMAGE="${WARDEN_TIDEWAYS_DAEMON_IMAGE:-ghcr.io/tideways/daemon:latest}"
      loadEnvFile "${WARDEN_HOME_DIR}/.env" "(TIDEWAYS_|NGINX_APM)"
      loadEnvFile "${WARDEN_ENV_PATH}/.env" "(TIDEWAYS_|NGINX_APM)"
      loadEnvFile "${WARDEN_ENV_PATH}/.env.local" "(TIDEWAYS_|NGINX_APM)"
      ;;
    nginx)
      if [[ ${WARDEN_TIDEWAYS:-0} -eq 1 || ${WARDEN_NGINX_APM:-0} -eq 1 ]]; then
        orig_appendEnvPartialIfExists "nginx-apm"
      fi
      if [[ ${WARDEN_TRAEFIK_V3:-0} -eq 1 ]]; then
        orig_appendEnvPartialIfExists "traefik-v3.nginx"
      fi
      ;;
    varnish)
      if [[ ${WARDEN_TRAEFIK_V3:-0} -eq 1 ]]; then
        orig_appendEnvPartialIfExists "traefik-v3.varnish"
      fi
      ;;
    "${WARDEN_ENV_TYPE}")
      if [[ ${WARDEN_TIDEWAYS:-0} -eq 1 ]]; then
        orig_appendEnvPartialIfExists "tideways"
        orig_appendEnvPartialIfExists "${WARDEN_ENV_TYPE}.tideways"
      fi
      ;;
  esac
}

source "${WARDEN_DIR}/commands/env.cmd"
