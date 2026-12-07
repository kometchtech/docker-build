# PowerDNS Recursor

![](https://img.shields.io/github/last-commit/kometchtech/docker-build.svg)
![](https://img.shields.io/docker/pulls/kometchtech/pdnsrec.svg)

[PowerDNS Recursor](https://www.powerdns.com/recursor.html) built from source. Multi-arch (amd64 / arm64).

## Image variants

| Tag | Dockerfile | Version file | Build system |
|---|---|---|---|
| `latest`, `<version>` | `Dockerfile` | `VERSION` | autoconf (`./configure`) |
| `alpha`, `<version>` | `Dockerfile.alpha` | `VERSION.alpha` | meson |
| `beta`, `<version>` | `Dockerfile.beta` | `VERSION.beta` | meson |

Recursor 5.5 pre-releases (alpha / beta) no longer ship `./configure` and are built with meson,
so they must not be built with the stable `Dockerfile`. Move the stable `Dockerfile` to meson
only once a stable release ships with meson. Each Dockerfile's `VERSION` default matches its
version file; downloads are verified with the PGP signature published by PowerDNS.

## Base image

- Build stage: `rust:slim` (Recursor 5.x contains Rust code)
- Runtime stage: `debian:stable-slim`, with `tini` as init

## Build

From the repository root:

```bash
docker build --build-arg VERSION="$(cat pdnsrec/VERSION)" \
  -t kometchtech/pdnsrec:$(cat pdnsrec/VERSION) pdnsrec

docker build --build-arg VERSION="$(cat pdnsrec/VERSION.alpha)" \
  -f pdnsrec/Dockerfile.alpha -t kometchtech/pdnsrec:alpha pdnsrec

docker build --build-arg VERSION="$(cat pdnsrec/VERSION.beta)" \
  -f pdnsrec/Dockerfile.beta -t kometchtech/pdnsrec:beta pdnsrec
```

Use the version file that matches the selected Dockerfile; do not tag alpha / beta as `latest`.

In CI (`.github/workflows/docker-build.yml`), changes to `Dockerfile[.alpha|.beta]` / `VERSION[.alpha|.beta]`
build the matching variant, and `workflow_dispatch` accepts `stable`, `alpha` or `beta`.

## Run

```bash
docker run -d --name pdnsrec \
  -p 53:53/udp -p 53:53/tcp \
  -v /path/to/recursor.yml:/etc/powerdns/recursor.yml:ro \
  kometchtech/pdnsrec:latest
```

The default command is:

```bash
pdns_recursor --disable-syslog --log-timestamp=yes --config-dir=/etc/powerdns \
  --lua-config-file=/etc/powerdns/recursor.lua
```

The image installs `recursor.lua` at that path, which loads
`/usr/share/pdns-recursor/lua-config/rootkeys.lua` to read the DNSSEC root
trust anchors from `/usr/share/dns/root.key` (`dns-root-data`). If you supply
your own Lua configuration, keep the `dofile` line or pass a different path
with `--lua-config-file`; the command-line option overrides
`lua_config_file` in a bind-mounted `recursor.yml`.

This command is wrapped by `ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/sbin/entrypoint.sh"]`
(the same entrypoint is used in `Dockerfile.alpha` and `Dockerfile.beta`), so `tini` and the
entrypoint script run before `pdns_recursor`. The container runs as the unprivileged
`pdns-recursor` user; runtime directories are prepared and chowned at build time (the
entrypoint only fixes ownership when started as root), and `cap_net_bind_service` is set on
`/usr/local/sbin/pdns_recursor` so port 53 can be bound. A healthcheck sends a DNS query to
`127.0.0.1` to verify the recursor responds. Any bind-mounted data directories
must be writable by the `pdns-recursor` user.

| Item | Value |
|---|---|
| Config directory | `/etc/powerdns` |
| Ports | `53/udp`, `53/tcp` (the optional web server port 8082 is not exposed by default; publish it manually if enabled in the config) |
| User | `pdns-recursor` (group `pdns-rec`), non-root |
| Data directories | `/var/lib/pdns-recursor`, `/var/run/pdns-recursor` |
| `TZ` | `Asia/Tokyo` |
| Healthcheck | DNS query to `127.0.0.1` |

## Documentation

<https://doc.powerdns.com/recursor/>
