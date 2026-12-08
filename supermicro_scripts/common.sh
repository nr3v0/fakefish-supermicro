#!/bin/bash
# Shared helper for the FakeFish provider for old Supermicro boards (X10 / X11 generation,
# Redfish 1.0.x). Their BMC already speaks Redfish for power and boot override; what it lacks is
# the standard VirtualMedia.InsertMedia / EjectMedia. It mounts an ISO through an OEM resource
# instead (Managers/1/VM1/CfgCD), which needs the board's out-of-band licence.
# FakeFish exports BMC_ENDPOINT (--remote-bmc: the BMC address) and BMC_USERNAME / BMC_PASSWORD
# (the caller's Basic Auth), which the BMC itself checks.
set -o pipefail
: "${BMC_ENDPOINT:?BMC_ENDPOINT not set}" "${BMC_USERNAME:?BMC_USERNAME not set}"
. "${FAKEFISH_LIB:-/opt/fakefish/lib/fakefish-lib.sh}"

case "$BMC_ENDPOINT" in *://*) SMC_BASE="${BMC_ENDPOINT%/}" ;; *) SMC_BASE="https://$BMC_ENDPOINT" ;; esac
SMC_SYSTEM="${SMC_SYSTEM:-/redfish/v1/Systems/1}"
SMC_MANAGER="${SMC_MANAGER:-/redfish/v1/Managers/1}"
SMC_VM="$SMC_MANAGER/VM1"

# smc METHOD PATH [json-body]: one Redfish call to the BMC, the reply on stdout. Credentials go
# to curl on stdin as a config file, so they never appear in the process list.
# Exit code 3 means the BMC rejected the user name or password: FakeFish answers 401.
smc() {
  local method=$1 path=$2 body=${3:-}
  local u=${BMC_USERNAME//\\/\\\\} p=${BMC_PASSWORD//\\/\\\\} out rc http args
  ff_tls "$SMC_BASE" || return 1
  args=(-K - -sS --max-time "${SMC_TIMEOUT:-30}" -X "$method" -w '\n%{http_code}')
  [ -n "$body" ] && args+=(-H 'Content-Type: application/json' --data-raw "$body")
  out=$(printf 'user = "%s:%s"\n' "${u//\"/\\\"}" "${p//\"/\\\"}" | ff_curl "${args[@]}" "$SMC_BASE$path")
  rc=$?
  [ "$rc" = 0 ] || { log_error "$method $path: cannot reach the BMC at $BMC_ENDPOINT"; return 1; }
  http=${out##*$'\n'}; out=${out%$'\n'*}
  case "$http" in
    2*) printf '%s\n' "$out"; return 0 ;;
    401) log_error "the BMC at $BMC_ENDPOINT rejected the credentials"; return "$FF_AUTH_EXIT" ;;
  esac
  # The BMC explains failures in @Message.ExtendedInfo; a missing licence is the common one.
  log_error "$method $path: HTTP $http $(jq -r '[.error["@Message.ExtendedInfo"][]?.Message] | join("; ")' <<<"$out" 2>/dev/null)"
  return 1
}

power_status() {
  local d; d=$(smc GET "$SMC_SYSTEM") || return $?
  jq -er '.PowerState | select(. == "On" or . == "Off")' <<<"$d" || { log_error "the BMC reports no usable PowerState"; return 1; }
}
# reset <ResetType>: On, ForceOff, ForceRestart, GracefulShutdown, ...
reset() { smc POST "$SMC_SYSTEM/Actions/ComputerSystem.Reset" "$(jq -cn --arg t "$1" '{ResetType: $t}')" >/dev/null; }

# Prints the image URL of the mounted virtual CD, or nothing.
media_mounted() {
  local d; d=$(smc GET "$SMC_VM") || return $?
  [ "$(jq -r '.["Members@odata.count"] // 0' <<<"$d")" != 0 ] || return 0
  d=$(smc GET "$(jq -r '.Members[0]["@odata.id"]' <<<"$d")") || return $?
  jq -r 'if .Inserted then (.Image // .ImageName // "mounted") else empty end' <<<"$d"
}
