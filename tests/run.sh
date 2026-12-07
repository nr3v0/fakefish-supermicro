#!/bin/bash
# Exercises every script against tests/fake-bmc.py. No BMC and no container needed:
#   tests/run.sh            (uses ../fakefish-ipmi/lib unless FAKEFISH_LIB is set)
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d); port=$((20000 + RANDOM % 20000)); port2=$((port + 1))
export FAKEFISH_LIB="${FAKEFISH_LIB:-$here/../fakefish-ipmi/lib/fakefish-lib.sh}" FAKEFISH_STATE_DIR="$work/state"
export BMC_ENDPOINT="http://127.0.0.1:$port" BMC_USERNAME=ADMIN BMC_PASSWORD='s3cret"x' MEDIA_POLL_SECONDS=0
python3 "$here/tests/fake-bmc.py" "$port" "$work/calls.log" & srv=$!
python3 "$here/tests/fake-bmc.py" "$port2" "$work/calls2.log" unlicensed & srv2=$!
trap 'kill $srv $srv2 2>/dev/null; rm -r "$work"' EXIT
for p in $port $port2; do for i in 1 2 3 4 5 6 7 8 9 10; do curl -s -o /dev/null "http://127.0.0.1:$p/x" && break; sleep 0.2; done; done
s="$here/supermicro_scripts"; fails=0
check() { # description, expected exit code (or "fail" for any non-zero), command...
  local what=$1 want=$2; shift 2
  "$@" >"$work/out" 2>"$work/err"; local rc=$?
  if [ "$rc" = "$want" ] || { [ "$want" = fail ] && [ "$rc" != 0 ]; }; then echo "ok    $what"; else echo "FAIL  $what (exit $rc, wanted $want)"; sed 's/^/        /' "$work/err"; fails=$((fails + 1)); fi
}
out_is() { [ "$(cat "$work/out")" = "$1" ] || { echo "FAIL  expected output '$1', got '$(cat "$work/out")'"; fails=$((fails + 1)); }; }
called() { grep -q "$1" "$work/calls.log" || { echo "FAIL  expected a call matching: $1"; fails=$((fails + 1)); }; }
not_called() { ! grep -q "$1" "$work/calls.log" || { echo "FAIL  unexpected call matching: $1"; fails=$((fails + 1)); }; }
resets() { grep -c "ComputerSystem.Reset" "$work/calls.log"; }
iso="http://192.0.2.10:8080/isos/agent.x86_64.iso"

check "status reads the BMC's PowerState"        0 "$s/status.sh"; out_is Off
check "a rejected password exits 3: status"      3 env BMC_PASSWORD=wrong "$s/status.sh"
check "a rejected password exits 3: mount"       3 env BMC_PASSWORD=wrong "$s/mountcd.sh" "$iso"
check "a rejected password exits 3: media status" 3 env BMC_PASSWORD=wrong "$s/mediastatus.sh"
check "an unreachable BMC exits 1, not 3"        1 env BMC_ENDPOINT=http://127.0.0.1:1 SMC_TIMEOUT=2 "$s/status.sh"
check "power off when off sends nothing"         0 "$s/poweroff.sh";           [ "$(resets)" = 0 ] || { echo "FAIL  a reset was sent"; fails=$((fails + 1)); }
check "graceful shutdown when off sends nothing" 0 "$s/gracefulshutdown.sh";   [ "$(resets)" = 0 ] || { echo "FAIL  a reset was sent"; fails=$((fails + 1)); }
check "restart from off is a power-on"           0 "$s/restart.sh";            called '"ResetType": "On"'; not_called ForceRestart
check "status is On afterwards"                  0 "$s/status.sh"; out_is On
: > "$work/calls.log"
check "power on when on sends nothing"           0 "$s/poweron.sh";            [ "$(resets)" = 0 ] || { echo "FAIL  a reset was sent"; fails=$((fails + 1)); }
check "restart while on is ForceRestart"         0 "$s/restart.sh";            called '"ResetType": "ForceRestart"'
check "graceful shutdown"                        0 "$s/gracefulshutdown.sh";   called '"ResetType": "GracefulShutdown"'
check "power off is ForceOff"                    0 "$s/poweroff.sh";           called '"ResetType": "ForceOff"'
check "status is Off afterwards"                 0 "$s/status.sh"; out_is Off
check "power on"                                 0 "$s/poweron.sh";            called '"ResetType": "On"'
: > "$work/calls.log"
check "media status prints nothing when empty"   0 "$s/mediastatus.sh";        out_is ""
check "unmount with nothing mounted"             0 "$s/unmountcd.sh";          not_called UnMount
check "mount splits the URL into server and path" 0 "$s/mountcd.sh" "$iso"
called 'PATCH /redfish/v1/Managers/1/VM1/CfgCD {"Host": "http://192.0.2.10:8080", "Password": "<hidden>", "Path": "/isos/agent.x86_64.iso", "Username": ""}'
called 'IsoConfig.Mount'
check "media status prints the mounted image"    0 "$s/mediastatus.sh";        out_is agent.x86_64.iso
: > "$work/calls.log"
check "mounting it again changes nothing"        0 "$s/mountcd.sh" "$iso";     not_called 'PATCH\|IsoConfig'
check "another image replaces it"                0 "$s/mountcd.sh" "http://192.0.2.10:8080/isos/other.iso?x=1"
[ "$(grep -o 'IsoConfig.[A-Za-z]*' "$work/calls.log" | tr '\n' ' ')" = "IsoConfig.UnMount IsoConfig.Mount " ] || { echo "FAIL  expected unmount, then mount"; fails=$((fails + 1)); }
check "media status drops the query string"      0 "$s/mediastatus.sh";        out_is other.iso
check "mount never changes the power state"      0 true;                       [ "$(resets)" = 0 ] || { echo "FAIL  a reset was sent"; fails=$((fails + 1)); }
check "unmount"                                  0 "$s/unmountcd.sh";          called 'IsoConfig.UnMount'
check "media status is empty again"              0 "$s/mediastatus.sh";        out_is ""
check "mount rejects a non-http URL"             1 "$s/mountcd.sh" "file:///etc/passwd"
check "mount rejects a URL without a path"       1 "$s/mountcd.sh" "http://192.0.2.10"
check "mount on a board without the licence fails and says why" 1 env BMC_ENDPOINT="http://127.0.0.1:$port2" "$s/mountcd.sh" "$iso"
grep -q "Not licensed" "$work/err" || { echo "FAIL  the licence message was not passed on"; fails=$((fails + 1)); }
check "boot once, UEFI by default"               0 "$s/bootfromcdonce.sh";     called '"BootSourceOverrideEnabled": "Once", "BootSourceOverrideTarget": "UefiUsbCd"'
check "boot once, Legacy"                        0 env BOOT_MODE=Legacy "$s/bootfromcdonce.sh"; called '"BootSourceOverrideTarget": "UsbCd"'
check "boot once, target from SMC_BOOT_TARGET"   0 env SMC_BOOT_TARGET=CD/DVD "$s/bootfromcdonce.sh"; called '"BootSourceOverrideTarget": "CD/DVD"'
check "boot once with a target the BMC refuses"  1 env SMC_BOOT_TARGET=Nonsense "$s/bootfromcdonce.sh"
grep -rq 's3cret' "$work/calls.log" "$work/state" 2>/dev/null && { echo "FAIL  the password was written somewhere"; fails=$((fails + 1)); }
echo; [ "$fails" = 0 ] && echo "all passed" || { echo "$fails failed"; exit 1; }
