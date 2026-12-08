# CoreDNS

[![Docker Pulls](https://img.shields.io/docker/pulls/kometchtech/coredns.svg)](https://hub.docker.com/r/kometchtech/coredns/)
[![Docker Version](https://img.shields.io/docker/v/kometchtech/coredns/latest.svg)](https://hub.docker.com/r/kometchtech/coredns/tags)
[![Docker Image Size](https://img.shields.io/docker/image-size/kometchtech/coredns/latest.svg)](https://hub.docker.com/r/kometchtech/coredns/)
[![GitHub last commit](https://img.shields.io/github/last-commit/kometchtech/docker-build.svg)](https://github.com/kometchtech/docker-build/commits/master/coredns)

[CoreDNS](https://coredns.io/) is a DNS server written in Go, built from source with multi-architecture support.

## Base images

- Build stage: `golang:1.27.3` (matches the `.go-version` pinned by CoreDNS's Makefile; update it together with `VERSION`)
- Runtime stage: `gcr.io/distroless/static-debian13:nonroot`

The runtime image is `gcr.io/distroless/static-debian13:nonroot` with `USER nonroot:nonroot` (UID 65532). `CAP_NET_BIND_SERVICE` is granted to `/coredns` at build time so the unprivileged process can bind port 53; no extra capability is required at runtime.

The image version is taken from [`VERSION`](VERSION) and passed explicitly as the `VERSION` build argument.

## Build

From the repository root:

```sh
docker build --build-arg VERSION="$(cat coredns/VERSION)" \
  -t kometchtech/coredns:$(cat coredns/VERSION) coredns
```

## Run

```bash
docker run -d --name coredns \
  -p 53:53/tcp -p 53:53/udp \
  -p 443:443/tcp -p 443:443/udp \
  -v "$(pwd)/Corefile:/Corefile:ro" \
  kometchtech/coredns:latest
```

The entrypoint is `["/coredns"]`. Timezone (`TZ`) defaults to `Asia/Tokyo`.

## Exposed ports

| Port | Protocol | Description |
|---|---|---|
| `53` | TCP/UDP | DNS queries |
| `443` | TCP/UDP | Additional DNS listener (as configured in the `Corefile`) |

## Configuration

CoreDNS reads a `Corefile` from its working directory (mount it at `/Corefile` as above). Example:

```corefile
.:53 {
    forward . 8.8.8.8:53
    log
}
```

## Environment variables

| Variable | Default | Description |
|---|---|---|
| `TZ` | `Asia/Tokyo` | Timezone setting |

## Documentation

<https://coredns.io/manual/toc/>
