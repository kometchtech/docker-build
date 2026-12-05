# syntax=docker/dockerfile:1.8.0
# -----------------------------------------------------
# Build stage: compile Knot DNS from source
# -----------------------------------------------------
FROM debian:stable AS build

# Environment
ARG VERSION="3.4.5"
ARG CFLAGS="-Os -fomit-frame-pointer"
ARG CXXFLAGS="${CFLAGS}"
ARG LDFLAGS="-Wl,--as-needed -rdynamic"

# Build dependencies
ARG BUILD_BASE="build-essential autoconf automake wget libtool"
ARG KNOT_DNS_BUILD_DEPS="${BUILD_BASE} ca-certificates pkg-config liblmdb-dev libmaxminddb-dev liburcu-dev libfstrm-dev \
                         libprotobuf-c-dev libprotobuf-dev libedit-dev zlib1g-dev libidn2-0-dev protobuf-c-compiler libxdp-dev \
                         libmnl-dev libnghttp2-dev libngtcp2-crypto-gnutls-dev libngtcp2-dev libgnutls28-dev libbpf-dev"

# Install dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qq install --no-install-recommends ${KNOT_DNS_BUILD_DEPS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Download the tarball and verify it with the checksum published upstream at
# secure.nic.cz. KNOT_SHA256 allows an out-of-band pinned digest instead.
ARG KNOT_SHA256=""
WORKDIR /tmp
RUN set -eu; \
    wget -nv "https://secure.nic.cz/files/knot-dns/knot-${VERSION}.tar.xz" -O "knot-${VERSION}.tar.xz"; \
    if [ -n "${KNOT_SHA256}" ]; then \
        echo "${KNOT_SHA256}  knot-${VERSION}.tar.xz" | sha256sum -c -; \
    else \
        wget -nv "https://secure.nic.cz/files/knot-dns/knot-${VERSION}.tar.xz.sha256" -O "knot-${VERSION}.tar.xz.sha256"; \
        sha256sum -c "knot-${VERSION}.tar.xz.sha256"; \
    fi; \
    tar Jxf "knot-${VERSION}.tar.xz" -C /tmp; \
    rm -f "knot-${VERSION}.tar.xz" "knot-${VERSION}.tar.xz.sha256"

# Build Knot DNS
WORKDIR /tmp/knot-${VERSION}
RUN autoreconf -if \
    && ./configure \
      --prefix=/usr/local \
      --with-configdir=/etc/knot \
      --with-rundir=/run/knot \
      --disable-fastparser \
      --disable-documentation \
      --enable-reuseport=auto \
      --enable-recvmmsg=auto \
      --enable-systemd=no \
      --enable-quic \
      --enable-dnstap \
      --disable-static \
      CFLAGS="${CFLAGS}" CXXFLAGS="${CFLAGS}" LDFLAGS="${LDFLAGS}" \
    && make -j $(nproc) \
    && make install DESTDIR=/tmp/root

# Copy and process sample configuration
RUN mkdir -p /tmp/root/etc/knot-dns \
    && cp "/tmp/knot-${VERSION}/samples/knot.sample.conf.in" /tmp/root/etc/knot-dns/knot.sample.conf \
    && sed -i 's|@storage_dir@|/var/lib/knot|g' /tmp/root/etc/knot-dns/knot.sample.conf \
    && sed -i 's|@run_dir@|/run/knot|g' /tmp/root/etc/knot-dns/knot.sample.conf \
    && sed -i 's|@conf_dir@|/etc/knot|g' /tmp/root/etc/knot-dns/knot.sample.conf

# -----------------------------------------------------
# Runtime dependencies stage: prepare runtime environment
# -----------------------------------------------------
FROM debian:stable-slim AS runtime

# Install runtime dependencies
ARG KNOT_DNS_RUNTIME_DEPS="libbpf1 libedit2 libfstrm0 libgnutls30 libidn2-0 liblmdb0 libmaxminddb0 tini \
                           libmnl0 libnghttp2-14 libngtcp2-crypto-gnutls8 libngtcp2-16 libprotobuf-c1 liburcu8 libxdp1 libcap2-bin"

RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qq install --no-install-recommends ${KNOT_DNS_RUNTIME_DEPS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /usr/local/share/man/*

# -----------------------------------------------------
# Final stage: combine runtime and compiled binaries
# -----------------------------------------------------
FROM runtime

# Pass VERSION from build stage to final image
ARG VERSION

# Copy binaries and libraries from build stage
COPY --from=build /tmp/root/ /

# Setup environment
ENV TZ=Asia/Tokyo \
    PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"

# Configure entrypoint
COPY entrypoint.sh /usr/local/sbin/
RUN chmod +x /usr/local/sbin/entrypoint.sh

# Create the unprivileged user and all writable directories at build time,
# then grant only the capability needed to bind DNS ports (<1024). This runs
# after every COPY so the ownership fixes, the confdb symlink and the linker
# cache rebuilt for the copied libraries are final in the published image.
RUN groupadd -r -g 999 knot \
    && useradd -r -u 999 -g 999 -d /var/lib/knot -s /sbin/nologin knot \
    && mkdir -p /etc/knot /run/knot /var/lib/knot /usr/local/var/lib \
    && rm -rf /usr/local/var/lib/knot \
    && ln -s /var/lib/knot /usr/local/var/lib/knot \
    && chown -R knot:knot /etc/knot /run/knot /var/lib/knot \
    && setcap 'cap_net_bind_service=+ep' "$(command -v knotd)" \
    && ldconfig

# Expose ports: DNS over UDP & TCP, DNS-over-TLS
EXPOSE 53/UDP 53/TCP 853/TCP

# Set default working directory
WORKDIR /etc/knot-dns

# Handle service termination gracefully
STOPSIGNAL SIGTERM

USER knot

# Liveness: confirm knotd is still running.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["/bin/sh", "-c", "grep -l knotd /proc/[0-9]*/comm >/dev/null 2>&1"]

# Define entrypoint
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/sbin/entrypoint.sh"]

# Add metadata labels (at the end to minimize layer invalidation)
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="Knot DNS authoritative server" \
      url="https://www.knot-dns.cz/" \
      version="${VERSION}"

# OCI image metadata
LABEL org.opencontainers.image.title="Knot DNS" \
      org.opencontainers.image.description="Knot DNS authoritative server" \
      org.opencontainers.image.url="https://www.knot-dns.cz/" \
      org.opencontainers.image.source="https://gitlab.nic.cz/knot/knot-dns" \
      org.opencontainers.image.documentation="https://www.knot-dns.cz/documentation/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
