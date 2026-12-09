# knot DNS

[![Docker Pulls](https://img.shields.io/docker/pulls/kometchtech/knot.svg)](https://hub.docker.com/r/kometchtech/knot)
[![Docker Image Version](https://img.shields.io/docker/v/kometchtech/knot.svg)](https://hub.docker.com/r/kometchtech/knot/tags)
[![Docker Image Size](https://img.shields.io/docker/image-size/kometchtech/knot/latest)](https://hub.docker.com/r/kometchtech/knot)
[![GitHub last commit](https://img.shields.io/github/last-commit/kometchtech/docker-build.svg)](https://github.com/kometchtech/docker-build/commits/master/knot)

<https://www.knot-dns.cz/>

## description

Knot DNS is a high-performance authoritative-only DNS server which supports all key features of the modern domain name system.

## Baseimage

- Build stage: `debian:stable`
- Runtime stage: `debian:stable-slim`, with `tini` as init

Knot DNS is compiled from source with QUIC and dnstap support; documentation and
systemd integration are disabled.

## Build

From the repository root:

```sh
docker build --build-arg VERSION="$(cat knot/VERSION)" \
  -t kometchtech/knot:$(cat knot/VERSION) knot
```

Pass the version from `VERSION` (currently `3.6.3`) as the `VERSION` build argument. Without it, the Dockerfile uses its own `ARG VERSION` default.

## Quick Start

```bash
docker run -d --name knot \
  -p 53:53/udp -p 53:53/tcp -p 853:853/tcp \
  -v /path/to/knot.conf:/etc/knot/knot.conf:ro \
  kometchtech/knot:latest
```

## config

| Item | Value |
|---|---|
| Config directory | `/etc/knot` |
| Config file | `/etc/knot/knot.conf` |
| Sample config | `/etc/knot-dns/knot.sample.conf` |
| Working directory | `/etc/knot-dns` |
| Data / run directories | `/var/lib/knot`, `/run/knot` |
| Runtime user | `knot` (non-root, UID:GID `999:999`, `CAP_NET_BIND_SERVICE` on `knotd`) |
| Config database | `/var/lib/knot/confdb` (`/usr/local/var/lib/knot` is a symlink to `/var/lib/knot`) |
| `TZ` | `Asia/Tokyo` |

On startup, `/usr/local/sbin/entrypoint.sh` (launched via `tini`) creates the
necessary directories, removes stale pid/socket files and initializes the
configuration database in `/var/lib/knot/confdb` via
`knotc -C /var/lib/knot/confdb conf-init` if needed. When no `/etc/knot/knot.conf`
exists, it copies the sample config there and sends logs to stdout. The sample
keeps `user: knot:knot` and the upstream loopback-only `listen` default; the
entrypoint no longer rewrites either. To listen on other interfaces, mount your
own `/etc/knot/knot.conf` or pass explicit `knotd` arguments. It then checks the
configuration with `knotc -c /etc/knot/knot.conf conf-check` and `exec`s
`knotd -c /etc/knot/knot.conf -v` with any extra arguments, so signals reach the
daemon and an exited `knotd` stops the container.

## Exposed Ports

| Port | Protocol |
|---|---|
| `53` | UDP/TCP |
| `853` | TCP |

## Signals

- `STOPSIGNAL SIGTERM`
- `ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/sbin/entrypoint.sh"]`
- The entrypoint `exec`s `knotd`; no `tail -f /dev/null` fallback is used.

> **Upgrading from the previous root-running image:** this image runs as the
> non-root `knot` user (UID:GID `999:999`). Before starting it, run a one-time
> `chown -R 999:999 <volume>` on any existing `/var/lib/knot` and `/run/knot`
> volumes (or named volumes) so the daemon can write to them. The compiled
> default confdb lives in `/var/lib/knot/confdb`; the old compiled path
> `/usr/local/var/lib/knot` is a symlink to `/var/lib/knot`, so no separate
> migration of that path is needed.
