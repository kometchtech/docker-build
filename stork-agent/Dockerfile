# Base images are pinned by digest (verified against Docker Hub on 2026-12-04).
# TODO: refresh these digests with Renovate when new golang/node/debian images are published.
FROM golang:latest@sha256:6c84d962396dfb090cedb41e7ec9e9f979888641bb159a317a2bcb11c4f99bd5 AS go

# Build Stork from the ISC release source using the upstream Rake tasks.
FROM node:current@sha256:6d0ae40489ede3f88e546051a5cfb39e4f84390909f8966590da1956b37ad65c AS builder
COPY --from=go /usr/local/go /usr/local/go
ENV PATH="/usr/local/go/bin:/root/go/bin:${PATH}"

# Install the tools needed by the Stork build system (gnupg verifies the release).
RUN apt-get update && apt-get install -y --no-install-recommends \
    ruby ruby-dev rake python3 python3-venv python3-dev python3-wheel \
    default-jre-headless build-essential git wget unzip gnupg \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# CI supplies VERSION from the image directory.
ARG VERSION=2.6.1
WORKDIR /src/stork

# Download and unpack the matching ISC source release. The detached PGP
# signature is checked with the official ISC code-signing key block published
# at https://www.isc.org/docs/isc-keyblock.asc (no hard-coded hashes).
RUN set -eu; \
    base="https://downloads.isc.org/isc/stork/${VERSION}/stork-${VERSION}.tar.gz"; \
    wget -q --tries=3 --timeout=30 "${base}" -O /tmp/stork.tar.gz; \
    wget -q --tries=3 --timeout=30 "${base}.asc" -O /tmp/stork.tar.gz.asc; \
    wget -q --tries=3 --timeout=30 "https://www.isc.org/docs/isc-keyblock.asc" -O /tmp/isc-keyblock.asc; \
    gpg --batch --no-tty --import /tmp/isc-keyblock.asc; \
    gpg --batch --no-tty --verify /tmp/stork.tar.gz.asc /tmp/stork.tar.gz; \
    tar -xzf /tmp/stork.tar.gz --strip-components=1; \
    rm -f /tmp/stork.tar.gz /tmp/stork.tar.gz.asc /tmp/isc-keyblock.asc

# Remove systemd units: Debian uses a merged /usr layout, and the container
# starts the binary directly rather than using systemd.
RUN rake build:agent_dist && rm -rf dist/agent/lib

# Keep the runtime image separate from the build toolchain.
FROM debian:stable-slim@sha256:a64d9dbf633e2a2503afac76be521dc25d9b5765150b30d31a3914d4ae969cab
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates procps \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && groupadd -r stork \
    && useradd -r -g stork -M -d /var/lib/stork-agent -s /usr/sbin/nologin stork \
    && install -d -o stork -g stork -m 0750 /var/lib/stork-agent \
    && install -d -o stork -g stork -m 0700 /var/lib/stork-agent/certs /var/lib/stork-agent/tokens \
    && install -d -o stork -g stork -m 0755 /usr/lib/stork-agent/hooks /etc/stork

# Copy the upstream distribution files into their expected locations.
COPY --from=builder /src/stork/dist/agent/ /

# COPY recreates /etc/stork with root ownership; hand the runtime dirs back to stork.
# The agent writes certs and its token under /var/lib/stork-agent.
RUN chown stork:stork /etc/stork \
    && chown -R stork:stork /var/lib/stork-agent

# Run unprivileged. Access to Kea/BIND config or control sockets must be
# granted explicitly (e.g. --group-add bind/_kea or readable bind mounts).
USER stork

# Agent listener and Kea/BIND 9 Prometheus exporters.
EXPOSE 8080 9547 9119

# The runtime image has no HTTP client, so use a package-free liveness check
# against the PID 1 process instead of probing the API endpoint.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
  CMD grep -qx stork-agent /proc/1/comm || exit 1
ENTRYPOINT ["/usr/bin/stork-agent"]

# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="ISC Stork Agent" \
      org.opencontainers.image.description="ISC Stork Agent for monitoring Kea and BIND 9" \
      org.opencontainers.image.url="https://stork.readthedocs.io/" \
      org.opencontainers.image.source="https://github.com/isc-projects/stork" \
      org.opencontainers.image.documentation="https://stork.readthedocs.io/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
