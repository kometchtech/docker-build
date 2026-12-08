# Build stage
# TODO: pin this mutable base tag by digest once verified against the registry.
FROM debian:stable AS build

# Environment variables (VERSION must stay in sync with the VERSION file).
ARG VERSION=1.26.2
ARG BUILD_BASE="build-essential make gawk autoconf automake libtool curl ldnsutils"
ARG BUILD_PKGS="libexpat1-dev libssl-dev libevent-dev libfl-dev libhiredis-dev libsodium-dev libnghttp2-dev libprotobuf-c-dev protobuf-c-compiler ca-certificates" 
ARG CFLAGS="-Os -fomit-frame-pointer"
ARG CXXFLAGS="${CFLAGS}"
ARG LDFLAGS="-Wl,--as-needed"

# Install build dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
    apt-get install -y --no-install-recommends ${BUILD_BASE} ${BUILD_PKGS} \
    && rm -rf /var/lib/apt/lists/* \
    && update-ca-certificates

# Download, verify and extract Unbound source. The .sha256 file is published
# by NLnet Labs next to the tarball; no checksum is hard-coded here.
WORKDIR /usr/src
RUN set -eu; \
    base="https://www.nlnetlabs.nl/downloads/unbound/unbound-${VERSION}.tar.gz"; \
    curl -fsSL "${base}" -o /tmp/unbound.tar.gz; \
    curl -fsSL "${base}.sha256" -o /tmp/unbound.tar.gz.sha256; \
    expected=$(tr -d '[:space:]' < /tmp/unbound.tar.gz.sha256); \
    case "${expected}" in ''|*[!0-9a-f]*) echo "invalid upstream checksum" >&2; exit 1;; esac; \
    printf '%s  /tmp/unbound.tar.gz\n' "${expected}" | sha256sum -c -; \
    tar -xzf /tmp/unbound.tar.gz --strip-components 1; \
    rm -f /tmp/unbound.tar.gz /tmp/unbound.tar.gz.sha256

# Configure and build Unbound
RUN ./configure \
    --prefix=/usr/local \
    --with-libevent \
    --sysconfdir=/etc/unbound \
    --with-conf-file=/etc/unbound/unbound.conf \
    --with-pidfile=/var/run/unbound/unbound.pid \
    --enable-subnet \
    --enable-sha2 \
    --disable-gost \
    --disable-ecdsa \
    --enable-tfo-server \
    --enable-tfo-client \
    --enable-cachedb \
    --with-libhiredis \
    --enable-dnscrypt \
    --with-libnghttp2 \
    --with-pthreads \
    --with-deprecate-rsa-1024 \
    && make -j$(nproc) \
    && make strip \
    && make install DESTDIR=/tmp/root

# Runtime stage
# TODO: pin this mutable base tag by digest once verified against the registry.
FROM debian:stable-slim

# Runtime dependencies. libevent-2.1-7 was renamed to libevent-2.1-7t64 in trixie;
# libcap2-bin provides setcap for the unprivileged port-53 bind.
# Keep only what the container actually needs at runtime: the shared libraries
# linked by unbound/unbound-control, openssl for unbound-control-setup, and curl
# for the build-time bootstrap download below. The former build tools
# (ldnsutils, expat, flex, bison, bsdmainutils) are never used at runtime.
ARG RUNTIME_PKGS="curl openssl libevent-2.1-7t64 ca-certificates tzdata \
                   libhiredis1.1.0 libsodium23 libnghttp2-14 \
                   libexpat1 libprotobuf-c1 libcap2-bin"

RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
    apt-get install -y --no-install-recommends ${RUNTIME_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Create unbound user and group up front so every later RUN can chown as needed.
RUN groupadd -r -g 999 unbound \
    && useradd -r -u 999 -g 999 -s /usr/sbin/nologin -d /etc/unbound unbound

# Copy Unbound files from build stage
COPY --from=build /tmp/root/ /
RUN ldconfig

# Upstream's example config chroots to /etc/unbound, which needs root. The
# image runs as unbound, so disable chroot in the shipped default config and
# point the pidfile at a directory owned by unbound. Mounted configs must do
# the same (chroot: ""; pidfile under /var/run/unbound/).
RUN printf '\nserver:\n    chroot: ""\n    pidfile: "/var/run/unbound/unbound.pid"\n\nremote-control:\n    control-enable: yes\n    control-interface: 127.0.0.1\n    control-port: 8953\n    server-key-file: "/var/lib/unbound/unbound_server.key"\n    server-cert-file: "/var/lib/unbound/unbound_server.pem"\n    control-key-file: "/var/lib/unbound/unbound_control.key"\n    control-cert-file: "/var/lib/unbound/unbound_control.pem"\n' >> /etc/unbound/unbound.conf

# Pre-bake bootstrap material at build time. The container never downloads
# root hints or the trust anchor at runtime; entrypoint.sh only copies these
# files into a mounted /etc/unbound when they are missing.
RUN set -eu; \
    install -d -o unbound -g unbound -m 0755 /usr/share/unbound/bootstrap; \
    curl -fsSL "https://www.internic.net/domain/named.root" -o /usr/share/unbound/bootstrap/named.root; \
    /usr/local/sbin/unbound-anchor -a /usr/share/unbound/bootstrap/root.key || :; \
    test -s /usr/share/unbound/bootstrap/root.key; \
    chown -R unbound:unbound /usr/share/unbound

# Allow the unprivileged process to bind the privileged DNS ports.
RUN setcap 'cap_net_bind_service=+ep' /usr/local/sbin/unbound \
    && ln -sf /usr/local/sbin/unbound /usr/sbin/unbound

# Set environment variables
ENV TZ=Asia/Tokyo

# Create necessary directories with correct permissions
RUN install -d -o unbound -g unbound -m 0755 /etc/unbound /var/run/unbound /var/lib/unbound \
    && chown -R unbound:unbound /etc/unbound /var/run/unbound /var/lib/unbound

# Copy entrypoint script
COPY entrypoint.sh /usr/local/sbin/
RUN chmod +x /usr/local/sbin/entrypoint.sh

# Expose ports
EXPOSE 53/tcp 53/udp 853/tcp

# Set working directory
WORKDIR /etc/unbound

# Tuned healthcheck: fail fast on a hung control socket, allow time to start.
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD unbound-control -c /var/lib/unbound/unbound.conf.runtime status || exit 1

# Drop root privileges for the running container.
USER unbound

# Set entrypoint and default command
ENTRYPOINT ["/usr/local/sbin/entrypoint.sh"]
CMD ["unbound", "-d", "-c", "/etc/unbound/unbound.conf"]

# Labels
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="Unbound is a validating, recursive, caching DNS resolver." \
      url="https://nlnetlabs.nl/projects/unbound/about/"

# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="Unbound" \
      org.opencontainers.image.description="Unbound is a validating, recursive, caching DNS resolver." \
      org.opencontainers.image.url="https://nlnetlabs.nl/projects/unbound/about/" \
      org.opencontainers.image.source="https://github.com/NLnetLabs/unbound" \
      org.opencontainers.image.documentation="https://www.unbound.net/documentation/index.html" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
