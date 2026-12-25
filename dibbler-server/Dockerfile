# syntax = docker/dockerfile:experimental
# Upstream is pinned to RELEASE1.0.1 (commit e8dcb86bfad2e8d3b811d56fa6514b47d1d3a6d4).
FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf AS build

# Environment
ARG VERSION="RELEASE1.0.1"
ARG VERSION_SHA="e8dcb86bfad2e8d3b811d56fa6514b47d1d3a6d4"
ARG BUILD_BASE="build-base binutils clang llvm lld make gawk autoconf automake libtool curl "
ARG BUILD_PKGS="${BUILD_BASE} ca-certificates linux-headers git  "
# -fcommon: RELEASE1.0.1 relies on pre-GCC-10 tentative definitions in headers.
ARG CFLAGS="-O2 -pthread -pipe -fPIC -fcommon -D_FORTIFY_SOURCE=2 -fPIE "
# sys/select.h: musl >= 1.2.4 no longer pulls fd_set in via other headers.
ARG CXXFLAGS="${CFLAGS} -include sys/select.h "
ARG LDFLAGS="-Wl,-O2 -Wl,--as-needed -Wl,-z,relro -Wl,-z,now "
# Use the default gcc/binutils toolchain. With clang, dibbler's
# lowlevel-linux-link-state.c fails to declare pthread_kill on musl.

# compile and install
RUN mkdir -p /usr/src /tmp/root/etc/dibbler/ \
    && apk add --update --no-cache ${BUILD_PKGS}
RUN git clone -b ${VERSION} --depth=1 https://github.com/tomaszmrugalski/dibbler.git /usr/src \
    && test "$(git -C /usr/src rev-parse HEAD)" = "${VERSION_SHA}"
WORKDIR /usr/src
# Minimal build-time compatibility shims for this pinned release on modern musl/gcc:
#  - glibc-only __uint*_t / u_int*_t -> C99 uint*_t
#  - glibc-only <bits/sigthread.h> -> local pthread_kill() prototype
RUN sed -i \
      -e 's/__uint32_t/uint32_t/g' \
      -e 's/__uint16_t/uint16_t/g' \
      -e 's/__uint8_t/uint8_t/g' \
      -e '2a #include <stdint.h>' \
      Port-linux/ethtool-local.h \
    && sed -i \
      -e 's/u_int32_t/uint32_t/g' \
      -e 's/u_int8_t/uint8_t/g' \
      -e '1i #include <stdint.h>' \
      Port-linux/utils.h \
    && sed -i 's|#include <bits/sigthread.h>|extern int pthread_kill(pthread_t, int);|' \
      Port-linux/lowlevel-linux-link-state.c
RUN autoreconf -ifv \
    && ./configure \
      CFLAGS="${CFLAGS}" CXXFLAGS="${CXXFLAGS}" LDFLAGS="${LDFLAGS}" \
      --sysconfdir=/etc/dibbler \
      --disable-static \
    && make -j "$(nproc)" install DESTDIR=/tmp/root
RUN ldconfig /
RUN cp /tmp/root/usr/local/share/doc/dibbler/examples/server.conf /tmp/root/etc/dibbler/server.conf \
    && rm -rf /tmp/root/usr/local/share/man/* /tmp/root/usr/local/share/doc/*


# runtime container build
FROM alpine:3.24@sha256:f59abe656b692d901e184be3445e084786602108599d2a51d229c0f5a48c71bf AS runtime

# install runtime dependencies
ARG RUN_PKGS="libstdc++ libgcc tzdata"

RUN apk add --no-cache --upgrade 'busybox>=1.37.0-r35' 'busybox-binsh>=1.37.0-r35' 'ssl_client>=1.37.0-r35' && \
    apk add --update --no-cache ${RUN_PKGS} libcap \
    && rm -rf /var/cache/apk/* /usr/local/share/man/* \
    && mkdir -p /var/lib/dibbler /etc/dibbler \
    && addgroup -S dibbler \
    && adduser -S -G dibbler -H dibbler

# Final container
FROM runtime
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      arch="amd64 arm64" \
      description="Portable DHCPv6 implementation" \
      url="http://klub.com.pl/dhcpv6/"

# Environment
ENV TZ Asia/Tokyo

# publish port TCP and UDP
EXPOSE 547/TCP 547/UDP

# service running
STOPSIGNAL SIGTERM

# volume
WORKDIR /etc/dibbler
#VOLUME ["/etc/dibbler", "/var/lib/dibbler"]

# Select entrypoint
CMD ["/usr/local/sbin/dibbler-server", "run"]

# Fetch binary images
COPY --from=build /tmp/root /
RUN ldconfig / \
    && setcap cap_net_bind_service=+ep /usr/local/sbin/dibbler-server \
    && chown -R dibbler:dibbler /etc/dibbler /var/lib/dibbler

USER dibbler
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 CMD ["/bin/sh", "-c", "grep -l dibbler-server /proc/[0-9]*/comm >/dev/null 2>&1"]

# OCI image metadata
ARG VERSION="RELEASE1.0.1"
LABEL org.opencontainers.image.title="Dibbler DHCPv6 Server" \
      org.opencontainers.image.description="Portable DHCPv6 implementation" \
      org.opencontainers.image.url="http://klub.com.pl/dhcpv6/" \
      org.opencontainers.image.source="https://github.com/tomaszmrugalski/dibbler" \
      org.opencontainers.image.documentation="http://klub.com.pl/dhcpv6/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
