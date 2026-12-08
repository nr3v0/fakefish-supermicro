# fakefish-supermicro

FakeFish (Redfish shim) in front of the BMC of an old Supermicro board: the X10 / X11 generation, whose
firmware speaks Redfish 1.0.x. Builds on the shared core from `../fakefish-ipmi` (`make core`).

## Why these boards need a shim

Their BMC already does power control and a one-time boot override through standard Redfish. What it lacks is the
standard virtual-media interface (`VirtualMedia.InsertMedia` / `EjectMedia`) that Metal3, the OpenShift
installers and similar tools call. It mounts an ISO through a Supermicro-specific resource instead:

| Standard Redfish, as the caller sends it | What this provider does on the BMC |
|---|---|
| `GET Systems/1` (`PowerState`) | reads `PowerState` from the BMC's `Systems/1` |
| `ComputerSystem.Reset` `On`, `ForceOff`, `ForceRestart`, `GracefulShutdown` | the same reset on the BMC; a restart of a machine that is off becomes `On` |
| `VirtualMedia.InsertMedia {"Image": "http://server/dir/file.iso"}` | `PATCH Managers/1/VM1/CfgCD` with the server and the path, then `IsoConfig.Mount` |
| `VirtualMedia.EjectMedia` | `IsoConfig.UnMount` |
| `GET VirtualMedia/Cd` | reads `Managers/1/VM1/CD1` |
| `PATCH Systems/1` boot once from `Cd` | `BootSourceOverrideEnabled: Once` with target `UefiUsbCd` (UEFI) or `UsbCd` (Legacy) |

**The ISO mount needs the board's out-of-band licence** (the BMC names it `DCMS` in its error). Without it
`InsertMedia` fails and the log says "Not licensed to perform this request". Power and boot override work
without the licence.

## State

Checked on one board, an X10SDV-TLN4F with BMC firmware 4.00 (Redfish 1.0.1), through a container built from
this repository: see "Checked on hardware" below. `make test` runs every script against a stand-in BMC.
Other boards and firmware versions are untested.

## Layout

| Path | What |
|---|---|
| `supermicro_scripts/` | The eight contract scripts, `mediastatus.sh` and `common.sh` |
| `tests/` | `fake-bmc.py` and `run.sh` (`make test`) |
| `examples/` | Start/stop scripts for throw-away containers |
| `quadlet/`, `quadlet.mk` | Quadlet template and the `render` / `install` targets |
| `.github/workflows/` | Build and push on a version tag |

## Behaviour worth knowing

- Credentials are the BMC user and password from the Redfish caller (Basic Auth). They reach `curl` on stdin,
  not on the command line, and are not stored. A rejected login is answered with 401.
- **The BMC reads the ISO itself, from the URL, while the machine uses it.** Nothing is copied to the BMC. The
  server must be reachable from the BMC's network for as long as the CD is in use, and `http://` or `https://`
  URLs only.
- Mounting the image that is already mounted changes nothing; mounting another one unmounts first.
- `mountcd.sh` and `unmountcd.sh` never change the power state.
- Boot once is a real override in the BMC, cleared by the BMC after the next boot. No key macro is involved.
  The target follows the boot mode the caller asks for; set `SMC_BOOT_TARGET` if a board wants another one
  (its `Systems/1` lists the values it accepts).
- The BMC keeps the last image location in `CfgCD` after an unmount and refuses to blank it. That is harmless:
  nothing is mounted until `IsoConfig.Mount` is called.

## Settings

Set on the container (`-e` or an env file). None is required.

| Variable | Default | Meaning |
|---|---|---|
| `SMC_BOOT_TARGET` | by boot mode | `BootSourceOverrideTarget` for boot once: `UefiUsbCd` for UEFI, `UsbCd` for Legacy |
| `FAKEFISH_DEFAULT_BOOT_MODE` | `UEFI` | Boot mode assumed when the caller names none (shared core setting) |
| `MEDIA_SHARE_USER`, `MEDIA_SHARE_PASSWORD` | empty | Login for the server holding the ISO, if it needs one |
| `SMC_SYSTEM` | `/redfish/v1/Systems/1` | The system resource on the BMC |
| `SMC_MANAGER` | `/redfish/v1/Managers/1` | The manager resource on the BMC |
| `SMC_TIMEOUT` | `30` | Seconds allowed for one call to the BMC |
| `POWER_WAIT_SECONDS` | `30` | How long to wait for the BMC to report the new power state |

## Build, test, run

```sh
make -C ../fakefish-ipmi core      # the shared base image, once
make test                          # scripts against the stand-in BMC
make build
cp .env.example .env               # set INSTANCES: <name>=<BMC address>=<port>
examples/start-fakefish.sh
```

Then point the Redfish client at `https://<this host>:<port>/redfish/v1/Systems/1` with the BMC's own user
and password. One container serves one board.

## Checked on hardware

X10SDV-TLN4F, BMC firmware 4.00, licensed. All calls went through FakeFish.

| Step | Result |
|---|---|
| `GET Systems/1` | `PowerState` as the BMC reports it |
| a wrong login | 401 |
| `InsertMedia` with an `http://` URL (107 MB ISO) | 204 in 3.0 s; `Inserted: true` |
| boot once from `Cd` (no mode given, so UEFI) | 204; the BMC shows `Once` / `UefiUsbCd` |
| `ForceRestart` | 204 in 1.5 s; two minutes later the screen shows the ISO's kernel booting, not the installed OS |
| the same by hand with target `UsbCd` (Legacy) and `On` from off | also booted the ISO; the BMC cleared the override afterwards |
| `EjectMedia` while the machine was using the CD | 204 in 3.0 s; `Inserted: false` |
| `ForceRestart` with no CD and no override | the installed OS came up from disk |
| `ForceOff` | 204 in 12.4 s; `PowerState: Off`. A second `ForceOff` returns 204 at once |

| `GracefulShutdown` with RHEL 9.6 at its login prompt | 204 in 1.3 s, and the BMC answers "Successfully Completed Request" when asked directly, but the machine was still on three minutes later. An IPMI soft power-off (`chassis power soft`) was ignored the same way, so this is the installed OS or the board not acting on the power button, not the provider. A caller that needs the machine off must follow up with `ForceOff` |

Not exercised on hardware: a `GracefulShutdown` that the OS acts on, an `https://` image URL, a server that needs a login.

## Not covered

- Boards without the licence: use a provider that brings its own media path (an IP-KVM) for the CD and keep
  the BMC for power.
- X12 and later boards do not need this: their BMC has the standard virtual-media actions.
- Serving the ISO from an SMB share (the BMC's web interface offers it) is untested here.

## Persistent service (Quadlet)

The same in every FakeFish provider repository (`quadlet.mk`, `quadlet/`):

```sh
cp .env.example .env      # INSTANCES="<name>=<BMC address>=<port> ..."
make render               # one unit per machine in out/, from quadlet/*.container.tpl (envsubst)
make diff                 # compare with the installed units
make install              # copy to ~/.config/containers/systemd/, restart the user services
make status
make uninstall
```

Each machine gets a rootless user unit `fakefish-<name>.service` that publishes its port, shares a lock folder
with the other instances on the host, and reads its settings from `~/.config/fakefish/fakefish-<name>.env`
(created from `quadlet/instance.env.example` on the first install; edit it, then restart the unit). An installed
unit that differs from the rendered one is not replaced unless you pass `FORCE=1`. With linger enabled
the units start at boot. For a registry image set `IMAGE=<registry>/<org>/fakefish-...` on the make command line
and uncomment `AutoUpdate=registry` in the template.

## Releases

`.github/workflows/release.yml` runs when a tag `vX.Y.Z` is pushed: tests, builds the image and pushes it with
that tag. By default it pushes to `ghcr.io/<owner>` with the workflow's own token and does not touch `latest`.
Repository variables change that: `REGISTRY`, `RUNNER` (a registry that is not reachable from the internet needs a
self-hosted runner), `PUSH_LATEST=true`, and the secrets `REGISTRY_USER` / `REGISTRY_PASSWORD`. The workflow has
not run yet.
