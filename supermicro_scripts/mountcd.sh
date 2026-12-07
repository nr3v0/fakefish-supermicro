#!/bin/bash
# Make the ISO at $1 the BMC's virtual CD and return once the BMC reports it inserted.
# The BMC reads the ISO itself, straight from the URL, while the machine uses it: the URL must
# stay reachable from the BMC's network for as long as the CD is in use.
# Does not change the machine's power state.
#   MEDIA_SHARE_USER / MEDIA_SHARE_PASSWORD   login for the server holding the ISO, if it needs one
. "$(dirname "$0")/common.sh"

url="${1:?usage: mountcd.sh <iso-url>}"
case "$url" in http://*|https://*) ;; *) log_error "image URL must be http:// or https://"; exit 1 ;; esac
# The BMC wants the server and the path separately.
rest="${url#*://}"; host="${url%%://*}://${rest%%/*}"; path="/${rest#*/}"
[ "$rest" != "${rest#*/}" ] || { log_error "image URL has no path: $url"; exit 1; }

ff_lock "media-$BMC_ENDPOINT" || exit 1

mounted=$(media_mounted) || exit $?
if [ "$mounted" = "$url" ]; then
  log_info "$(basename "$path") is already mounted"
  exit 0
fi
if [ -n "$mounted" ]; then
  smc POST "$SMC_VM/CfgCD/Actions/IsoConfig.UnMount" '{}' >/dev/null || { log_error "could not unmount the current image"; exit 1; }
fi
smc PATCH "$SMC_VM/CfgCD" "$(jq -cn --arg h "$host" --arg p "$path" --arg u "${MEDIA_SHARE_USER:-}" --arg w "${MEDIA_SHARE_PASSWORD:-}" \
    '{Host: $h, Path: $p, Username: $u, Password: $w}')" >/dev/null || { rc=$?; log_error "the BMC did not accept the image location"; exit "$rc"; }
smc POST "$SMC_VM/CfgCD/Actions/IsoConfig.Mount" '{}' >/dev/null || { log_error "mounting $(basename "$path") failed"; exit 1; }
for _ in 1 2 3 4 5 6 7 8 9 10; do
  [ "$(media_mounted)" = "$url" ] && { log_info "mounted $(basename "$path")"; exit 0; }
  sleep "${MEDIA_POLL_SECONDS:-2}"
done
log_error "the BMC does not report $(basename "$path") as mounted"
exit 1
