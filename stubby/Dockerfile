# syntax=docker/dockerfile:1.8.0

# Base stage with common build dependencies
FROM debian:stable AS base-build

# Install base build dependencies
ARG BUILD_BASE="cmake build-essential pkg-config autoconf automake libtool xz-utils curl gettext git libyaml-dev ca-certificates libssl-dev"
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qqq install --no-install-recommends ${BUILD_BASE} \
    && mkdir -p /usr/src /tmp/root

# Build getdns from source
FROM base-build AS getdns-build

# v1.7.3 tag -> commit verified with:
# git ls-remote https://github.com/getdnsapi/getdns.git refs/tags/v1.7.3^{}
ARG GETDNS_VERSION="1.7.3"
ARG GETDNS_COMMIT="d98d307e64a368693df2289d071b1589c232c7cb"
ARG BUILD_PKGS="libidn2-dev check libev-dev libuv1-dev libevent-dev "
ARG CFLAGS="-O2 -pthread -pipe -fPIC -fPIE -fomit-frame-pointer"
ARG CXXFLAGS="${CFLAGS}"
ARG LDFLAGS="-Wl,-O2 -Wl,--as-needed -Wl,-z,relro -Wl,-z,now"

# Create required directories first
RUN mkdir -p \
       /tmp/root/var/stubby/ \
       /tmp/root/etc/stubby/ \
       /tmp/root/usr/local/lib/ \
       /tmp/root/usr/local/include

RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qqq install --no-install-recommends ${BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && ldconfig

# Clone the exact tagged commit (no mutable tag/branch dependency).
# Submodule gitlinks come from that commit; verify none are unresolved or modified.
WORKDIR /usr/src
RUN git init . \
    && git remote add origin https://github.com/getdnsapi/getdns.git \
    && git fetch --depth 1 origin "${GETDNS_COMMIT}" \
    && git checkout --detach FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "${GETDNS_COMMIT}" \
    && git submodule update --init \
    && ! git submodule status | grep -E '^[-+]' \
    && cmake \
        -DENABLE_SYSTEMD=OFF \
        -DENABLE_STUB_ONLY=ON \
        -DUSE_LIBIDN2=OFF \
        -S . -B build \
    && cmake --build build --parallel "$(nproc)" \
    && cmake --install build

# Copy required libraries and files
RUN ldconfig / \
    && cp -r /usr/local/lib/* /tmp/root/usr/local/lib/ \
    && cp -r /usr/local/include/* /tmp/root/usr/local/include/

# Build Stubby
FROM getdns-build AS stubby-build

# v0.4.3 tag -> commit verified with:
# git ls-remote https://github.com/getdnsapi/stubby.git refs/tags/v0.4.3^{}
ARG VERSION=0.4.3
ARG STUBBY_VERSION="0.4.3"
ARG STUBBY_COMMIT="8571f6aba6827a74588f0d0e645d363c9ab045d1"
ARG BUILD_PKGS="libyaml-dev unbound-anchor "
ENV CC=gcc \
    CXX=g++

RUN test "${VERSION}" = "${STUBBY_VERSION}" \
    || { echo "ERROR: update STUBBY_COMMIT for VERSION ${VERSION}" >&2; exit 1; }

# Install additional dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qqq install --no-install-recommends ${BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p \
       /tmp/root/etc/unbound \
       /tmp/root/root/.getdns \
       /tmp/root/usr/local/bin

# Build Stubby from the exact tagged commit (overrides the getdns submodule copy)
RUN rm -rf /usr/src/stubby && mkdir -p /usr/src/stubby
WORKDIR /usr/src/stubby
RUN git init . \
    && git remote add origin https://github.com/getdnsapi/stubby.git \
    && git fetch --depth 1 origin "${STUBBY_COMMIT}" \
    && git checkout --detach FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "${STUBBY_COMMIT}" \
    && cmake -DENABLE_SYSTEMD=OFF . \
    && make -j"$(nproc)" \
    && make install DESTDIR=/tmp/root

# Configure Stubby. Fail the build if the anchor bootstrap or the published
# IANA checksum verification fails (no blind curl, no `|| true`).
RUN unbound-anchor -v -a "/tmp/root/etc/unbound/getdns-root.key" \
    && cp /usr/src/stubby/stubby.yml.example /tmp/root/etc/stubby/stubby.yml \
    && rm -rf /tmp/root/usr/local/share /tmp/root/usr/local/include \
    && curl -fSsL --retry 3 https://data.iana.org/root-anchors/root-anchors.xml \
        -o /tmp/root-anchors.xml \
    && curl -fSsL --retry 3 https://data.iana.org/root-anchors/checksums-sha256.txt \
        -o /tmp/checksums-sha256.txt \
    && expected=$(grep -E '^[0-9a-f]{64}  root-anchors\.xml$' /tmp/checksums-sha256.txt | cut -d' ' -f1) \
    && actual=$(sha256sum /tmp/root-anchors.xml | cut -d' ' -f1) \
    && [ -n "$expected" ] \
    && [ "$expected" = "$actual" ] \
    && cp /tmp/root-anchors.xml /tmp/root/root/.getdns/root-anchors.xml


# Runtime base image
FROM debian:stable-slim AS runtime-base

# libcap2-bin is used once to grant cap_net_bind_service; dnsutils provides dig for HEALTHCHECK.
ARG RUN_PKGS="libyaml-0-2 libuv1 libev4 libevent-2.1-7 tini libidn2-0 ca-certificates libp11-kit0 libssl3 libcap2-bin dnsutils"
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qqq install --no-install-recommends ${RUN_PKGS} \
    && apt-get purge -y --auto-remove -o APT::AutoRemove::RecommendsImportant=false \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Final runtime image
FROM runtime-base AS final
ARG VERSION=0.4.3

# Copy built Stubby and configuration
COPY --from=stubby-build /tmp/root/ /

# Create an unprivileged runtime user, own the writable paths and grant only
# the low-port bind capability needed to listen on 53/udp and 53/tcp.
COPY entrypoint.sh /usr/local/bin/
RUN addgroup --system stubby \
    && adduser --system --ingroup stubby --no-create-home --home /var/cache/stubby stubby \
    && mkdir -p /etc/stubby /etc/unbound /var/cache/stubby \
    && chown -R stubby:stubby /etc/stubby /etc/unbound /var/cache/stubby \
    && chmod +x /usr/local/bin/entrypoint.sh \
    && setcap cap_net_bind_service=+ep /usr/local/bin/stubby \
    && getcap /usr/local/bin/stubby

# Update library cache
RUN ldconfig /

# Environment
ENV TZ=Asia/Tokyo

# Publish DNS ports
EXPOSE 53/UDP 53/TCP

# Service control
STOPSIGNAL SIGTERM

HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD dig +short +time=2 +tries=1 @127.0.0.1 example.org A | grep -q .

# Working directory and entrypoint configuration with tini
WORKDIR /etc/stubby
USER stubby
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
CMD ["/usr/local/bin/stubby", "-l"]

# Add LABEL at the end to reduce layer impact in multi-stage builds
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      url="https://dnsprivacy.org/wiki/display/DP/DNS+Privacy+Daemon+-+Stubby" \
      description="Stubby is the name given to a mode of using getdns which enables \
                   it to act as a local DNS Privacy stub resolver (using DNS-over-TLS)."

# OCI image metadata
LABEL org.opencontainers.image.title="Stubby" \
      org.opencontainers.image.description="Stubby is a mode of using getdns which enables it to act as a local DNS Privacy stub resolver using DNS-over-TLS." \
      org.opencontainers.image.url="https://dnsprivacy.org/wiki/display/DP/DNS+Privacy+Daemon+-+Stubby" \
      org.opencontainers.image.source="https://github.com/getdnsapi/stubby" \
      org.opencontainers.image.documentation="https://dnsprivacy.org/wiki/display/DP/DNS+Privacy+Daemon+-+Stubby" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
