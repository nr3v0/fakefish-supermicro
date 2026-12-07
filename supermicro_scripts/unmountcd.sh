#!/bin/bash
# Detach the virtual CD. Succeeds if nothing is mounted.
. "$(dirname "$0")/common.sh"
ff_lock "media-$BMC_ENDPOINT" 120 || exit 1
mounted=$(media_mounted) || exit $?
if [ -z "$mounted" ]; then
  log_info "nothing is mounted"
  exit 0
fi
smc POST "$SMC_VM/CfgCD/Actions/IsoConfig.UnMount" '{}' >/dev/null || exit $?
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [ -z "$(media_mounted)" ] && exit 0
  sleep "${MEDIA_POLL_SECONDS:-2}"
done
log_error "the BMC still reports an image as mounted"
exit 1
