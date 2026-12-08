# syntax = docker/dockerfile:1.8.0
# check=error=true
# ===== Build Stage =====
FROM rust:slim AS build

# Define arguments
ARG VERSION="5.4.9"
ARG BUILD_PKGS="build-essential autoconf automake libtool curl libboost-all-dev liblua5.3-dev \
        luajit libluajit-5.1-dev libedit-dev libsodium-dev libprotobuf-dev libgnutls28-dev \
        libatomic-ops-dev libsnmp-dev libfstrm-dev libcurl4-openssl-dev pkg-config gnupg gpgv"

# Set optimization flags
ARG CFLAGS="-Os -fomit-frame-pointer"
ARG CXXFLAGS="${CFLAGS}"
ARG LDFLAGS="-Wl,--as-needed -rdynamic"

# Install development packages and build dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qqq && \
    apt-get install -y --no-install-recommends ${BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Create build directory
WORKDIR /usr/src

# Download and extract source code, verified with the published PowerDNS PGP signature.
# Keyblock: https://doc.powerdns.com/powerdns-keyblock.asc (documented in the Recursor compile docs).
RUN curl -fsSL "https://downloads.powerdns.com/releases/pdns-recursor-${VERSION}.tar.xz" -o pdns-recursor.tar.xz && \
    curl -fsSL "https://downloads.powerdns.com/releases/pdns-recursor-${VERSION}.tar.xz.asc" -o pdns-recursor.tar.xz.asc && \
    curl -fsSL "https://doc.powerdns.com/powerdns-keyblock.asc" -o /tmp/powerdns-keyblock.asc && \
    gpg --dearmor < /tmp/powerdns-keyblock.asc > /tmp/powerdns-keyring.gpg && \
    gpgv --keyring /tmp/powerdns-keyring.gpg pdns-recursor.tar.xz.asc pdns-recursor.tar.xz && \
    rm -f pdns-recursor.tar.xz.asc /tmp/powerdns-keyblock.asc /tmp/powerdns-keyring.gpg && \
    tar xf pdns-recursor.tar.xz --strip-components=1 && \
    rm -f pdns-recursor.tar.xz

# Configure build
RUN ./configure \
      --prefix=/usr/local \
      --sysconfdir=/etc/powerdns \
      --localstatedir=/var \
      --libdir=/usr/local/lib \
      --libexecdir=/usr/local/lib \
      --disable-static \
      --with-net-snmp \
      --with-service-group=pdns-recursor \
      --with-service-user=pdns-recursor \
      --with-lua \
      --enable-dns-over-tls \
      CFLAGS="${CFLAGS}" CXXFLAGS="${CXXFLAGS}" LDFLAGS="${LDFLAGS}"

# Compile and install
RUN make -j$(( $(nproc) > 6 ? 6 : $(nproc) )) install DESTDIR=/tmp/root && \
    strip /tmp/root/usr/local/bin/* /tmp/root/usr/local/sbin/* 2>/dev/null || true && \
    rm -rf /tmp/root/usr/local/share/man/* \
           /tmp/root/usr/local/share/doc/*

# ===== Runtime Stage =====
FROM debian:stable-slim AS runtime

# Install runtime dependencies
ARG RUN_PKGS="libboost-context1.83.0 libboost-filesystem1.83.0 libboost-system1.83.0 libboost-thread1.83.0 \
              liblua5.3-0 libluajit-5.1-2 libedit2 libprotobuf32 libsodium23 tzdata libgnutls30 \
              libatomic1 ca-certificates tini libsnmp40 libfstrm0 libcurl4 libcap2-bin ldnsutils \
              dns-root-data"

RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
    apt-get -y install --no-install-recommends ${RUN_PKGS} && \
    groupadd -r pdns-rec && \
    useradd -r -g pdns-rec -s /bin/false -d /etc pdns-recursor && \
    rm -rf /var/lib/apt/lists/* /usr/local/share/man/* /var/tmp/* && \
    mkdir -p /etc/powerdns /usr/share/pdns-recursor/lua-config \
             /var/lib/pdns-recursor/nod /var/lib/pdns-recursor/udr /var/run/pdns-recursor

# Environment configuration
ENV TZ=Asia/Tokyo

# Copy built binaries
COPY --from=build /tmp/root/ /

# Install the default Lua configuration and the root key helper it loads.
COPY ./recursor.lua /etc/powerdns/recursor.lua
COPY ./rootkeys.lua /usr/share/pdns-recursor/lua-config/rootkeys.lua

RUN ldconfig \
    && setcap cap_net_bind_service=+ep /usr/local/sbin/pdns_recursor \
    && chown -R pdns-recursor:pdns-rec /etc/powerdns /var/lib/pdns-recursor /var/run/pdns-recursor

# Add entrypoint script
COPY ./entrypoint.sh /usr/local/sbin/
RUN chmod +x /usr/local/sbin/entrypoint.sh

# Run as an unprivileged user; cap_net_bind_service on pdns_recursor allows binding port 53
USER pdns-recursor

# Expose ports
# The optional web server (8082) is not exposed; publish it manually if enabled in the config.
EXPOSE 53/udp 53/tcp

# A DNS response from the local recursor means it is serving
HEALTHCHECK --interval=30s --timeout=5s --start-period=5s --retries=3 \
    CMD drill @127.0.0.1 example.com A | grep -q 'rcode:' || exit 1

# Stop signal
STOPSIGNAL SIGTERM

# Execution configuration
WORKDIR /etc/powerdns
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/sbin/entrypoint.sh"]
CMD ["pdns_recursor", "--disable-syslog", "--log-timestamp=yes", "--config-dir=/etc/powerdns", \
     "--lua-config-file=/etc/powerdns/recursor.lua"]

# Metadata configuration (placed at the end for build cache optimization)
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="The PowerDNS Recursor is a high-end, high-performance resolving name server which powers the DNS resolution of at least a hundred million subscribers." \
      url="https://www.powerdns.com/recursor.html"

# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="PowerDNS Recursor" \
      org.opencontainers.image.description="The PowerDNS Recursor is a high-end, high-performance resolving name server." \
      org.opencontainers.image.url="https://www.powerdns.com/recursor.html" \
      org.opencontainers.image.source="https://github.com/PowerDNS/pdns" \
      org.opencontainers.image.documentation="https://doc.powerdns.com/recursor/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
