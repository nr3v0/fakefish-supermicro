#!/bin/bash
# Start one FakeFish container per board. Settings come from ../.env; per-board overrides
# from examples/<name>.env if that file exists.
set -euo pipefail
here=$(cd "$(dirname "$0")/.." && pwd)
set -a; . "$here/.env"; set +a
locks="${XDG_RUNTIME_DIR:-/tmp}/fakefish-locks"; mkdir -p "$locks"
for inst in $INSTANCES; do
  case "$inst" in *=*) IFS== read -r name ip port <<<"$inst" ;; *) IFS=: read -r name ip port <<<"$inst" ;; esac
  args=(-d --rm --name "fakefish-$name" --network host -v "$locks:/run/fakefish-locks:z" -e FAKEFISH_LOCK_DIR=/run/fakefish-locks)
  for v in SMC_BOOT_TARGET FAKEFISH_DEFAULT_BOOT_MODE MEDIA_SHARE_USER MEDIA_SHARE_PASSWORD; do
    [ -n "${!v:-}" ] && args+=(-e "$v")
  done
  [ -f "$here/examples/$name.env" ] && args+=(--env-file "$here/examples/$name.env")
  podman run "${args[@]}" "$IMAGE" --remote-bmc "$ip" --listen-port "$port" --tls-mode=adhoc
done
