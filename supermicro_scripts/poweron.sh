#!/bin/bash
# Power on and return once the BMC reports On. No-op if the machine is already on.
. "$(dirname "$0")/common.sh"
st=$(power_status) || exit $?
if [ "$st" = On ]; then
  log_info "machine behind $BMC_ENDPOINT is already on"
  exit 0
fi
reset On || exit $?
wait_for_state On "${POWER_WAIT_SECONDS:-30}"
