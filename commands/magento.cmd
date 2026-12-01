#!/usr/bin/env bash
[[ ! ${WARDEN_DIR} ]] && >&2 echo -e "\033[31mThis script is not intended to be run directly!\033[0m" && exit 1

WARDEN_ENV_PATH="$(locateEnvPath)" || exit $?
loadEnvConfig "${WARDEN_ENV_PATH}" || exit $?

WARDEN_ENV_MAGENTO_COMMAND="${WARDEN_ENV_MAGENTO_COMMAND:-bin/magento}"
WARDEN_ENV_MAGENTO_CONTAINER="${WARDEN_ENV_MAGENTO_CONTAINER:-php-fpm}"

trap '' ERR

"$WARDEN_BIN" env exec "${WARDEN_ENV_MAGENTO_CONTAINER}" \
  "${WARDEN_ENV_MAGENTO_COMMAND}" "${WARDEN_PARAMS[@]}" "$@"
