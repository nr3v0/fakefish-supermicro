#!/bin/bash
# Hard power off (ForceOff) and return once the BMC reports Off. This is the fencing path.
. "$(dirname "$0")/common.sh"
st=$(power_status) || exit $?
if [ "$st" = Off ]; then
  log_info "machine behind $BMC_ENDPOINT is already off"
  exit 0
fi
reset ForceOff || exit $?
wait_for_state Off "${POWER_WAIT_SECONDS:-30}"
