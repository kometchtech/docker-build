# syntax=docker/dockerfile:1.8.0
# check=error=true

# Base image for all stages
FROM debian:stable AS base

ARG VERSION

# Common build flags
ARG BUILD_PKGS="build-essential binutils ca-certificates curl xz-utils \
                pkg-config ninja-build python3-pip python3-dev python3-setuptools \
                python3-wheel clang lld gnupg gpgv"

# Install base packages
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get install -y --no-install-recommends ${BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && CLANG_VER=$(ls /usr/bin/clang-[0-9]* 2>/dev/null | grep -oP 'clang-\K[0-9]+' | sort -rn | head -1) && test -n "${CLANG_VER}" \
    && update-alternatives --install /usr/bin/clang clang /usr/bin/clang-${CLANG_VER} 100 \
    && update-alternatives --install /usr/bin/clang++ clang++ /usr/bin/clang++-${CLANG_VER} 100 \
    && update-alternatives --install /usr/bin/lld lld /usr/bin/lld-${CLANG_VER} 100

# Install a pinned Meson version via pip (required for Kea 3.0.0).
# Hashes are the published PyPI digests for meson 1.12.1 (wheel and sdist).
ARG MESON_VERSION="1.12.1"
ARG MESON_WHEEL_SHA256="930bc7542cbd9f57009e182fd014eba48cf1a0180a7b9006d2d32d8f168d8b02"
ARG MESON_SDIST_SHA256="ab0a6ca09f8ef70c564c8241fb5a23957886a0b53fb58412b5e07eaf07dba743"
RUN printf 'meson==%s --hash=sha256:%s --hash=sha256:%s\n' \
        "${MESON_VERSION}" "${MESON_WHEEL_SHA256}" "${MESON_SDIST_SHA256}" \
        > /tmp/meson-requirements.txt \
    && pip3 install --break-system-packages --no-cache-dir --require-hashes \
        -r /tmp/meson-requirements.txt \
    && rm -f /tmp/meson-requirements.txt \
    && ln -sf /usr/local/bin/meson /usr/bin/meson

# Common environment variables and build flags
ENV TZ=Asia/Tokyo \
    CC=clang \
    CXX=clang++ \
    CFLAGS="-O2 -pthread -pipe -fPIC -fPIE -fomit-frame-pointer -Wno-enum-constexpr-conversion" \
    CXXFLAGS="-O2 -pthread -pipe -fPIC -fPIE -fomit-frame-pointer -Wno-enum-constexpr-conversion -std=c++20" \
    LDFLAGS="-Wl,-O2 -Wl,--as-needed -Wl,-z,relro -Wl,-z,now -fuse-ld=lld"

# Build log4cplus library
FROM base AS log4cplus-builder

ENV LOG4CPLUS="2.1.2"

# SHA-256 of the upstream REL_2_1_2 log4cplus-2.1.2.tar.xz, verified against
# the detached PGP signature published with that release (signing subkey
# F382EC2398BD73002563988B28AFD82182748280 of Vaclav Haisman's key
# E406292F7D08BBB00846131404B89D51DFE5A215).
ARG LOG4CPLUS_SHA256="fbdabb4ef734fe1cc62169b23f0b480cc39127ac7b09b810a9c1229490d67e9e"

# Download, verify and extract log4cplus
RUN mkdir -p /usr/local/src \
    && LOG4CPLUS_TAG=$(echo "${LOG4CPLUS}" | tr '.' '_') \
    && curl -fSL "https://github.com/log4cplus/log4cplus/releases/download/REL_${LOG4CPLUS_TAG}/log4cplus-${LOG4CPLUS}.tar.xz" -o log4cplus.tar.xz \
    && echo "${LOG4CPLUS_SHA256}  log4cplus.tar.xz" | sha256sum -c - \
    && tar xf log4cplus.tar.xz --strip-components=1 -C /usr/local/src \
    && rm -f log4cplus.tar.xz

# Build log4cplus
WORKDIR /usr/local/src
RUN ./configure \
        CFLAGS="${CFLAGS}" \
        CXXFLAGS="${CXXFLAGS}" \
        LDFLAGS="${LDFLAGS}" \
        --disable-static \
        --enable-shared \
        --prefix=/usr/local \
    && make -j$(nproc) \
    && make install-exec DESTDIR=/opt/log4cplus \
    && make install-data DESTDIR=/opt/log4cplus \
    && find /opt/log4cplus -name "*.la" -delete \
    && find /opt/log4cplus -name "*.a" -delete

# Build Kea
FROM base AS kea-builder

ARG KEA_BUILD_PKGS="libboost-dev libboost-system-dev postgresql-server-dev-all \
                 default-libmysqlclient-dev bison flex perl libssl-dev python3-dev"
# Install kea build dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get install -y --no-install-recommends ${KEA_BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /usr/share/man/* /usr/share/doc/*

# Copy log4cplus from previous stage
COPY --from=log4cplus-builder /opt/log4cplus /

# Update library paths
RUN ldconfig

# Set up environment for Kea build (fix for undefined variable warnings)
ENV PKG_CONFIG_PATH="/usr/local/lib/pkgconfig:/usr/lib/pkgconfig:/usr/share/pkgconfig" \
    LD_LIBRARY_PATH="/usr/local/lib:/usr/lib"

ARG VERSION

WORKDIR /usr/src/kea

# Download the Kea tarball and its detached signature from ISC. The signing
# key comes from ISC's published code-signing keyblock; gpgv must report a
# good signature by an ISC "Code-Signing Key" before the source is extracted.
RUN set -eu; \
    curl -fsSL https://www.isc.org/docs/isc-keyblock.asc -o /tmp/isc-keyblock.asc; \
    gpg --batch --dearmor -o /usr/share/keyrings/isc-code-signing.gpg /tmp/isc-keyblock.asc; \
    rm -f /tmp/isc-keyblock.asc; \
    curl -fsSL "https://ftp.isc.org/isc/kea/${VERSION}/kea-${VERSION}.tar.xz" -o kea.tar.xz; \
    curl -fsSL "https://ftp.isc.org/isc/kea/${VERSION}/kea-${VERSION}.tar.xz.asc" -o kea.tar.xz.asc; \
    gpgv --status-fd 1 --keyring /usr/share/keyrings/isc-code-signing.gpg \
        kea.tar.xz.asc kea.tar.xz > /tmp/kea-gpgv.log 2>&1; \
    grep -Eq '^\[GNUPG:\] GOODSIG [0-9A-F]{16} .+\(Code-Signing Key\) <[^>]+@isc\.org>$' /tmp/kea-gpgv.log; \
    grep -Eq '^\[GNUPG:\] VALIDSIG [0-9A-F]{40} ' /tmp/kea-gpgv.log; \
    tar -xf kea.tar.xz --strip-components=1; \
    rm -f kea.tar.xz kea.tar.xz.asc /tmp/kea-gpgv.log

# Configure Kea build with Meson
RUN meson setup build \
        --prefix=/usr/local \
        --sysconfdir=/etc \
        --buildtype=release \
        --strip \
        --default-library=shared \
        -D mysql=enabled \
        -D postgresql=enabled

# Build Kea
RUN meson compile -C build -j $(nproc) \
    && DESTDIR=/opt/kea meson install -C build

# Strip binaries and remove unnecessary files
RUN find /opt/kea -type f -executable -exec strip --strip-unneeded {} \; 2>/dev/null || true \
    && rm -rf /opt/kea/usr/local/share/man \
           /opt/kea/usr/local/include \
           /opt/kea/usr/local/share/doc \
           /opt/kea/usr/local/lib/pkgconfig \
           /opt/kea/usr/local/lib/*.a

# Final image
FROM debian:stable-slim

ARG RUNTIME_PKGS="libboost-system1.83.0 libpq5 tzdata libc6 libatomic1 libsqlite3-0 \
                  libbz2-1.0 libmariadb3 tini ca-certificates libssl3 libcap2-bin"

# Install runtime dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq \
    && apt-get install -y --no-install-recommends ${RUNTIME_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
              /usr/local/share/man/* \
              /usr/share/doc/* \
              /usr/share/info/* \
              /var/cache/debconf/*

# Create the unprivileged runtime user and every writable directory up front,
# so the entrypoint never needs root-only mkdir/chown operations.
RUN groupadd -r kea \
    && useradd -r -g kea -d /var/lib/kea -s /sbin/nologin kea \
    && mkdir -p /etc/kea /var/lib/kea /usr/local/var/run/kea /usr/local/var/log \
    && chown -R kea:kea /etc/kea /var/lib/kea /usr/local/var/run/kea /usr/local/var/log

# Copy built binaries and libraries
COPY --from=log4cplus-builder /opt/log4cplus /
COPY --from=kea-builder /opt/kea /

# Add entrypoint script; grant only the capabilities needed for privileged
# DHCP/DHCPv6 ports instead of running the daemons as root.
COPY entrypoint.sh /usr/local/bin/
# COPY --from=kea-builder recreated /usr/local/var/{run,lib}/kea with root
# ownership. Kea's compiled-in default lease path is /usr/local/var/lib/kea,
# so point it at /var/lib/kea (the documented bind-mount/volume path) and
# restore unprivileged ownership before dropping privileges.
RUN mkdir -p /usr/local/var/lib && rm -rf /usr/local/var/lib/kea \
    && ln -s /var/lib/kea /usr/local/var/lib/kea \
    && chown -R kea:kea /etc/kea /var/lib/kea /usr/local/var/run/kea /usr/local/var/log

RUN chmod +x /usr/local/bin/entrypoint.sh \
    && ldconfig \
    && kea-dhcp4 -v \
    && kea-dhcp6 -v \
    && setcap 'cap_net_bind_service,cap_net_raw+ep' "$(command -v kea-dhcp4)" \
    && setcap 'cap_net_bind_service,cap_net_raw+ep' "$(command -v kea-dhcp6)"

# Environment
ENV TZ=Asia/Tokyo

# Published listeners only. UDP 68 is the DHCP client port, and the management
# / API ports 8000 (legacy Control Agent), 8004 (DHCPv4 API) and 8006 (DHCPv6
# API) are intentionally not exposed; publish them explicitly with -p if used.
EXPOSE 67/udp 547/tcp 547/udp 8080/tcp

# Configure container
STOPSIGNAL SIGTERM
WORKDIR /etc/kea

USER kea

# Liveness: at least one Kea DHCP daemon must be running.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["/bin/sh", "-c", "grep -l kea-dhcp /proc/[0-9]*/comm >/dev/null 2>&1"]

ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]

# Metadata labels (placed at the end to minimize layer cache impact)
ARG KEA_VERSION
ARG LOG4CPLUS_VERSION
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="Kea ${KEA_VERSION} - Open source DHCP server implementation by ISC" \
      version="${KEA_VERSION}" \
      url="https://www.isc.org/kea/" \
      org.opencontainers.image.title="ISC Kea DHCP Server" \
      org.opencontainers.image.description="Kea is an open source implementation of the Dynamic Host Configuration Protocol (DHCP) servers" \
      org.opencontainers.image.version="${KEA_VERSION}" \
      org.opencontainers.image.url="https://www.isc.org/kea/" \
      org.opencontainers.image.source="https://github.com/kometchtech/kea-docker" \
      log4cplus.version="${LOG4CPLUS_VERSION}"
