#!/bin/bash
# Prints On or Off, as the BMC reports it. Non-zero exit if it cannot tell.
. "$(dirname "$0")/common.sh"
power_status
