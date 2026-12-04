# ISC Stork Agent

ISC のリリースソースからエージェントをビルドします。ビルドと設定については
[サーバー側の README](../stork-server/README.md) を参照してください。

## Image details

| Item | Value |
|---|---|
| Base images | `golang:latest`, `node:current` and `debian:stable-slim`, all pinned by verified digest (build/runtime) |
| Runtime user | Unprivileged `stork` user; `/var/lib/stork-agent` is pre-created and owned by it |
| Exposed ports | `8080`, `9547`, `9119` (agent listener and Kea/BIND 9 Prometheus exporters) |
| Entrypoint | `/usr/bin/stork-agent` |
| Version file | `VERSION` (ISC release source used by the build) |

The agent now runs as `stork`, so grant access to the Kea/BIND 9 config files,
control sockets and logs explicitly (for example via `--group-add <host-gid-of-bind>`/`<host-gid-of-kea>`
or readable bind mounts) if you rely on automatic detection.

The source tarball is verified at build time with the PGP signature published by
ISC; the build fails if verification fails.

## Build

From the repository root:

```sh
docker build --build-arg VERSION="$(cat stork-agent/VERSION)" \
  -t kometchtech/stork-agent:$(cat stork-agent/VERSION) stork-agent
```
