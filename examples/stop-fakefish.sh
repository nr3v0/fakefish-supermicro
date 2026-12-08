#!/bin/bash
# Stop the containers started by start-fakefish.sh.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
set -a; . "$here/.env"; set +a
for inst in $INSTANCES; do podman stop "fakefish-${inst%%[:=]*}" 2>/dev/null || true; done
