#!/bin/bash
# Boot once from the virtual CD: a real one-time override in the BMC, no key macro needed.
# The BMC clears it after the next boot.
#   SMC_BOOT_TARGET   the BootSourceOverrideTarget to set. Default: UefiUsbCd when the caller
#                     asks for UEFI (BOOT_MODE, set by FakeFish), UsbCd for Legacy.
. "$(dirname "$0")/common.sh"
target="${SMC_BOOT_TARGET:-}"
if [ -z "$target" ]; then
  case "${BOOT_MODE:-UEFI}" in Legacy|legacy) target=UsbCd ;; *) target=UefiUsbCd ;; esac
fi
smc PATCH "$SMC_SYSTEM" "$(jq -cn --arg t "$target" '{Boot: {BootSourceOverrideEnabled: "Once", BootSourceOverrideTarget: $t}}')" >/dev/null || exit $?
log_info "boot once from $target is set"
