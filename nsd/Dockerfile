# syntax = docker/dockerfile:1.8.0
# ===== Common Build Base =====
FROM debian:stable AS common-build-base

# Common build environment and packages
ARG COMMON_BUILD="build-essential make gawk autoconf automake libtool curl ca-certificates binutils pkg-config"
ARG CFLAGS="-Os -fomit-frame-pointer"
ARG CXXFLAGS="${CFLAGS}"
ARG LDFLAGS="-Wl,--as-needed -rdynamic"

# Install common packages needed for all builds
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qqq --no-install-recommends install ${COMMON_BUILD} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ===== Build Stage for NSD =====
FROM common-build-base AS build

# Build-specific packages
ARG VERSION
ARG BUILD_PKGS="libexpat1-dev libssl-dev libevent-dev zlib1g-dev bison libfl-dev \
		libprotobuf-c-dev protobuf-c-compiler libfstrm-dev"

# Install additional build packages
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y -qqq --no-install-recommends install ${BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Create build directories and user
RUN mkdir -p /tmp/build /tmp/root/etc/nsd \
    && groupadd nsd \
    && useradd -g nsd -s /dev/null -d /etc nsd

# Download and extract NSD source, verified with the checksum published by NLnet Labs
RUN curl -fsSL "https://www.nlnetlabs.nl/downloads/nsd/nsd-${VERSION}.tar.gz.sha256" -o nsd.tar.gz.sha256 \
    && curl -fsSL "https://www.nlnetlabs.nl/downloads/nsd/nsd-${VERSION}.tar.gz" -o nsd.tar.gz \
    && printf '%s  %s\n' "$(cat nsd.tar.gz.sha256)" nsd.tar.gz | sha256sum -c - \
    && tar xf nsd.tar.gz --strip-components=1 -C /tmp/build \
    && rm -f nsd.tar.gz nsd.tar.gz.sha256

# Compile and install
WORKDIR /tmp/build
RUN autoreconf -if \
    && ./configure \
      --prefix=/usr/local \
      --with-zonesdir=/etc/nsd/zones \
      --with-dbfile=/var/cache/nsd/zone.db \
      --with-xfrdfile=/var/cache/nsd/xfrd.state \
      --with-xfrdir=/var/cache/nsd \
      --with-pidfile=/var/run/nsd/nsd.pid \
      --sysconfdir=/etc \
      --disable-static \
      --with-user=nsd \
      --with-libevent \
      --with-ssl \
      --enable-ratelimit \
      --enable-packed \
      --enable-year2038 \
      CFLAGS="${CFLAGS}" CXXFLAGS="${CXXFLAGS}" LDFLAGS="${LDFLAGS}" \
    && make -j$(nproc) \
    && make install DESTDIR=/tmp/root \
    && cp /tmp/root/etc/nsd/nsd.conf.sample /tmp/root/etc/nsd/nsd.conf


    # Remove unnecessary files to reduce image size; /var/run is a symlink in
    # the runtime image, so do not stage a real directory at that path here.
RUN rm -rf /tmp/root/var/run \
    && find /tmp/root/usr/local/share/doc -type f -delete 2>/dev/null || true \
    && find /tmp/root/usr/local/share/man -type f -delete 2>/dev/null || true

# ===== Runtime Stage =====
FROM debian:stable-slim AS runtime

# Runtime dependencies
ENV RUN_PKGS="openssl libevent-2.1-7 ca-certificates ldnsutils tzdata tini libprotobuf-c1 libfstrm0 libcap2-bin"
ENV TZ=Asia/Tokyo
ENV PATH="/usr/local/sbin:/usr/local/bin:${PATH}"

# Setup runtime environment
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get -y --no-install-recommends install ${RUN_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /usr/local/share/man/* \
    && mkdir -p /var/cache/nsd/nsd-xfr /var/run/nsd /etc/nsd/zones \
    && chmod -R 0755 /var/cache/nsd /var/run/nsd /etc/nsd/zones \
    && chmod 1777 /tmp \
    && groupadd -r nsd \
    && useradd -r -g nsd -s /sbin/nologin -d /etc/nsd nsd

# Copy NSD from build stage
WORKDIR /etc/nsd
COPY --from=build /tmp/root/ /

# Add entrypoint script
COPY entrypoint.sh /usr/local/sbin/
# Route control clients to the generated runtime config as well.
RUN mv /usr/local/sbin/nsd-control /usr/local/sbin/nsd-control.real \
    && printf '#!/bin/sh\nfor arg in "$@"; do\n    [ "${arg}" = "-c" ] && exec /usr/local/sbin/nsd-control.real "$@"\ndone\nexec /usr/local/sbin/nsd-control.real -c /var/cache/nsd/nsd.conf.runtime "$@"\n' > /usr/local/sbin/nsd-control \
    && chmod +x /usr/local/sbin/nsd-control

RUN chmod +x /usr/local/sbin/entrypoint.sh \
    && ldconfig \
    && setcap cap_net_bind_service=+ep /usr/local/sbin/nsd \
    && chown -R nsd:nsd /etc/nsd/zones /var/cache/nsd /var/run/nsd \
    && chmod 1777 /tmp

# Run as an unprivileged user; cap_net_bind_service on nsd allows binding port 53
USER nsd

# Configure ports and signal
EXPOSE 53/tcp 53/udp 8952/tcp
STOPSIGNAL SIGTERM

# A DNS response from the local server means NSD is serving
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD nsd-control -c /var/cache/nsd/nsd.conf.runtime status >/dev/null 2>&1 || exit 1

# Set entrypoint and default command
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/sbin/entrypoint.sh"]
CMD ["nsd", "-d", "-c", "/etc/nsd/nsd.conf"]

# Label information (at the end to minimize impact on build caching)
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="NLnet Labs Name Server Daemon (NSD) - Authoritative DNS server" \
      url="https://nlnetlabs.nl/projects/nsd/about/"

# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="NSD" \
      org.opencontainers.image.description="NLnet Labs Name Server Daemon (NSD) - Authoritative DNS server" \
      org.opencontainers.image.url="https://nlnetlabs.nl/projects/nsd/about/" \
      org.opencontainers.image.source="https://github.com/NLnetLabs/nsd" \
      org.opencontainers.image.documentation="https://www.nlnetlabs.nl/projects/nsd/nsd.conf.5.html" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
