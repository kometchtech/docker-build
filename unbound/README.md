# Unbound

[![Docker Pulls](https://img.shields.io/docker/pulls/kometchtech/unbound.svg)](https://hub.docker.com/r/kometchtech/unbound/)
[![Docker Version](https://img.shields.io/docker/v/kometchtech/unbound/latest.svg)](https://hub.docker.com/r/kometchtech/unbound/tags)
[![Docker Image Size](https://img.shields.io/docker/image-size/kometchtech/unbound/latest.svg)](https://hub.docker.com/r/kometchtech/unbound/)
[![GitHub last commit](https://img.shields.io/github/last-commit/kometchtech/docker-build.svg)](https://github.com/kometchtech/docker-build/commits/master/unbound)

[Unbound](https://www.nlnetlabs.nl/projects/unbound/) is a validating, recursive, caching DNS resolver, built from source with multi-architecture support.

## Base images

- Build stage: `debian:stable`
- Runtime stage: `debian:stable-slim`

The image version is taken from [`VERSION`](VERSION) and passed explicitly as the `VERSION` build argument.

## Features

- Runs as a dedicated, unprivileged `unbound` user/group (`USER unbound`, UID:GID `999:999`); `cap_net_bind_service` is set on `/usr/local/sbin/unbound` so port 53/853 can be bound without root
- Built with DNS-over-QUIC support (`--with-libngtcp2`). Debian stable ships an older libngtcp2, so libngtcp2 1.13.0 (the minimum supported by Unbound) is built from the pinned upstream release tarball and linked against the system OpenSSL 3.5
- Build stage verifies the source tarball against the `.sha256` file published by NLnet Labs
- Root hints (`named.root`) and the trust anchor (`root.key`) are pre-baked at build time under `/usr/share/unbound/bootstrap`; no root-only setup or downloads happen at runtime
- `unbound-control` credentials are generated on first start in `/var/lib/unbound` (pre-created and owned by `unbound` at build time), never baked into the image. The shipped config points `server-key-file`, `server-cert-file`, `control-key-file` and `control-cert-file` there, so `/etc/unbound` can be read-only or root-owned
- Entrypoint `/usr/local/sbin/entrypoint.sh` only copies the pre-baked root hints/trust anchor into a mounted `/etc/unbound` when they are missing; it never writes control credentials there
- Default command: `unbound -d -c /etc/unbound/unbound.conf`
- Healthcheck: `unbound-control status` every 30s (5s timeout, 30s start period, 3 retries)
- Timezone (`TZ`) defaults to `Asia/Tokyo`
- Working directory: `/etc/unbound`

## Build

From the repository root:

```sh
docker build --build-arg VERSION="$(cat unbound/VERSION)" \
  -t kometchtech/unbound:$(cat unbound/VERSION) unbound
```

## Run

```bash
docker run -d --name unbound \
  -p 53:53/tcp -p 53:53/udp -p 853:853/tcp -p 853:853/udp \
  -v /path/to/unbound.conf:/etc/unbound/unbound.conf:ro \
  kometchtech/unbound:latest
```

## Exposed ports

| Port | Protocol | Description |
|---|---|---|
| `53` | TCP/UDP | DNS queries |
| `853` | TCP | DNS over TLS |
| `853` | UDP | DNS over QUIC (when enabled in config) |

## Configuration

Mount your configuration at `/etc/unbound/unbound.conf`. The entrypoint copies the pre-baked root trust anchor (`root.key`) and root hints (`named.root`) into `/etc/unbound` on first start when they are missing (no network access); if the mount is read-only it logs a warning and unbound falls back to its built-in hints and trust anchor. Control keys and certificates live in `/var/lib/unbound` and are generated there on first start, so **`/etc/unbound` may be a read-only, root-owned bind mount**. `/var/lib/unbound` and `/var/run/unbound` must remain writable by the runtime user `unbound:unbound` (UID:GID `999:999`).

Because the container runs as `unbound` (UID:GID `999:999`), a custom config must set `chroot: ""` (chroot requires root), place its pidfile under `/var/run/unbound/`, and enable `remote-control` for the healthcheck. If you override `remote-control`, keep the four `*-key-file`/`*-cert-file` options pointing under `/var/lib/unbound` (or provide those files yourself). The shipped default config already does this.

### DNS-over-QUIC (DoQ)

DoQ support is compiled in, but the shipped config sets `quic-port: 0` because no TLS certificate is bundled. To serve DoQ, mount a config that sets a QUIC port and a TLS certificate/key, for example:

```yaml
server:
    chroot: ""
    pidfile: "/var/run/unbound/unbound.pid"
    interface: 0.0.0.0@853
    quic-port: 853
    tls-service-key: "/etc/unbound/tls.key"
    tls-service-pem: "/etc/unbound/tls.pem"
```

The snippet above only shows the DoQ-specific parts; keep the `remote-control` settings (and any other options you need) from your usual config so the healthcheck keeps working. A custom config without `tls-service-key`/`tls-service-pem` must explicitly set `quic-port: 0`; otherwise Unbound tries to initialize QUIC at startup and exits. DoQ uses UDP, so publish `853/udp` in addition to the TCP port.

## Environment variables

| Variable | Default | Description |
|---|---|---|
| `TZ` | `Asia/Tokyo` | Timezone setting |

## Documentation

<https://www.unbound.net/documentation/index.html>
