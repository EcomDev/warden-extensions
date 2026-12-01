#!/usr/bin/env bash
[[ ! ${WARDEN_DIR} ]] && >&2 echo -e "\033[31mThis script is not intended to be run directly!\033[0m" && exit 1

WARDEN_ENV_PATH="$(locateEnvPath)" || exit $?
loadEnvConfig "${WARDEN_ENV_PATH}" || exit $?

loadEnvFile "${WARDEN_HOME_DIR}/.env" "TIDEWAYS_"
loadEnvFile "${WARDEN_ENV_PATH}/.env" "TIDEWAYS_"
loadEnvFile "${WARDEN_ENV_PATH}/.env.local" "TIDEWAYS_"

WARDEN_ENV_TIDEWAYS_COMMAND="${WARDEN_ENV_TIDEWAYS_COMMAND:-tideways}"
WARDEN_ENV_TIDEWAYS_CONTAINER="${WARDEN_ENV_TIDEWAYS_CONTAINER:-php-tideways}"

if [[ ${#WARDEN_PARAMS[@]} -eq 1 && "${WARDEN_PARAMS[0]}" == "import" && $# -eq 0 ]]; then
  TIDEWAYS_TOKEN="${TIDEWAYS_CLI_TOKEN:-${TIDEWAYS_INIT_API_TOKEN:-}}"
  if [[ -n "${TIDEWAYS_TOKEN}" ]]; then
    WARDEN_PARAMS+=("${TIDEWAYS_TOKEN}")
    if [[ -n "${TIDEWAYS_CLI_ENDPOINT:-}" ]]; then
      WARDEN_PARAMS+=(--endpoint "${TIDEWAYS_CLI_ENDPOINT}")
    fi
  fi
fi

trap '' ERR

"$WARDEN_BIN" env exec "${WARDEN_ENV_TIDEWAYS_CONTAINER}" \
  "${WARDEN_ENV_TIDEWAYS_COMMAND}" "${WARDEN_PARAMS[@]}" "$@"
