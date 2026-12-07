#!/bin/bash
# Prints the file name of the image the BMC has mounted as its virtual CD, or nothing.
# FakeFish runs this for GET VirtualMedia/Cd, so the answer survives a container restart.
. "$(dirname "$0")/common.sh"
mounted=$(media_mounted) || exit $?
[ -z "$mounted" ] || basename "${mounted%%\?*}"
