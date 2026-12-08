# Changelog

Semantic versioning: MAJOR for a change an existing deployment has to follow, MINOR for something new, PATCH
for a fix. The number is in `VERSION`.

## 0.2.2 (2026-12-08)

### Security
- From the core: `unifi-pdu` is built with Go 1.27.

## 0.2.1 (2026-12-08)

### Added
- From the core: `unifi-pdu` honours `TLS_PIN=auto` for the UniFi controller.

## 0.2.0 (2026-12-08)

### Added
- `TLS_PIN=auto` (the core's trust on first use) applies to the BMC.
- `.github/workflows/test.yml`: the tests run on every pull request and on pushes to `main`.
- `VERSION`, the image label `org.opencontainers.image.version`, `PLATFORM=` for other architectures.

### Changed
- `make run` / `make stop` (in `quadlet.mk`) replace the start and stop scripts; the containers are named
  `fakefish-run-<name>`. `.env` holds only `INSTANCES`; settings live in the per-machine env file.

### Removed
- `examples/`.

## 0.1.0

Everything before version numbers were kept. Images of that time were published as `latest` only.
