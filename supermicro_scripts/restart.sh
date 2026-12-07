#!/bin/bash
# Hard restart whether the machine is on or off: ForceRestart when on, a plain power-on when off
# (the BMC refuses ForceRestart for a machine that is off).
. "$(dirname "$0")/common.sh"
st=$(power_status) || exit $?
if [ "$st" = On ]; then reset ForceRestart || exit $?; else reset On || exit $?; fi
wait_for_state On "${POWER_WAIT_SECONDS:-30}"
