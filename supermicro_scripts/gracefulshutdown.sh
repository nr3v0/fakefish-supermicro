#!/bin/bash
# Ask the OS to shut down (ACPI power button). Returns at once; the OS decides how long it takes.
. "$(dirname "$0")/common.sh"
st=$(power_status) || exit $?
if [ "$st" = Off ]; then
  log_info "machine behind $BMC_ENDPOINT is already off"
  exit 0
fi
reset GracefulShutdown
