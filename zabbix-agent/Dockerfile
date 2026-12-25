# syntax=docker/dockerfile:1.8.0
FROM alpine:3.24 AS build

# source build
ARG MAJOR_VERSION=5.4
ARG VERSION=${MAJOR_VERSION}.0
# SHA-256 published in the upstream Debian source descriptor:
# https://repo.zabbix.com/zabbix/5.4/ubuntu/pool/main/z/zabbix/zabbix_5.4.0-1+ubuntu18.04.dsc
# Update this together with VERSION.
ARG ZBX_SHA256="501e148beef457a6a379ea4e318832d6c2c5a06176ea389d44581df8562dcb95"
ENV ZBX_SOURCES="https://repo.zabbix.com/zabbix/${MAJOR_VERSION}/ubuntu/pool/main/z/zabbix/zabbix_${VERSION}.orig.tar.gz"
ENV BUILD_PKGS="build-base clang autoconf automake openssl-dev pcre-dev coreutils libevent-dev curl lld llvm "
ARG CFLAGS="-O2 -pthread -pipe -fPIC -fPIC -D_FORTIFY_SOURCE=2 -fPIE "
ARG CXXFLAGS="${CFLAGS}"
ARG LDFLAGS="-Wl,-O2 -Wl,--as-needed -Wl,-z,relro -Wl,-z,now -fuse-ld=lld "
ENV CC="clang" \
    CXX="clang++" \
    AR="llvm-ar" \
    NM="llvm-nm" \
    RANLIB="llvm-ranlib" \
    LD="ld.lld" \
    STRIP="llvm-strip"

# dependencies package
RUN apk add --no-cache -t .build-dep ${BUILD_PKGS}
WORKDIR /tmp
RUN curl -fSsL --retry 3 "${ZBX_SOURCES}" -o "zabbix-${VERSION}.tar.gz" \
    && printf '%s  %s\n' "${ZBX_SHA256}" "zabbix-${VERSION}.tar.gz" > "zabbix-${VERSION}.sha256" \
    && sha256sum -c "zabbix-${VERSION}.sha256" \
    && rm -rf "zabbix-${VERSION}.sha256" \
    && tar xf "zabbix-${VERSION}.tar.gz" \
    && rm -rf "zabbix-${VERSION}.tar.gz"
# build
WORKDIR /tmp/zabbix-${VERSION}
RUN autoreconf -if \
    && ./configure \
       --datadir=/usr/lib \
       --libdir=/usr/lib/zabbix \
       --prefix=/usr \
       --sysconfdir=/etc/zabbix \
       --enable-agent \
       --enable-ipv6 \
       --with-openssl \
       --silent \
       CFLAGS="${CFLAGS}" CXXFLAGS="${CXXFLAGS}" LDFLAGS="${LDFLAGS}" \
    && make -j"$(nproc)" -s 1>/dev/null \
    && make install DESTDIR=/tmp/root
RUN ldconfig /
RUN rm -rf /tmp/root/usr/share/man /tmp/root/usr/local/share/man \
    && cp src/zabbix_agent/zabbix_agentd /tmp/root/usr/sbin/zabbix_agentd \
    && cp src/zabbix_get/zabbix_get /tmp/root/usr/bin/zabbix_get \
    && cp src/zabbix_sender/zabbix_sender /tmp/root/usr/bin/zabbix_sender \
    && cp conf/zabbix_agentd.conf /tmp/root/etc/zabbix/zabbix_agentd.conf


# Environment
FROM alpine:3.24 AS runtime

ARG RUN_PKGS="bash iputils libevent pcre openssl tzdata"

# runtime build
RUN addgroup zabbix && \
    adduser -S \
            -D -G zabbix \
            -h /var/lib/zabbix/ \
            zabbix && \
    mkdir -p /etc/zabbix /etc/zabbix/zabbix_agentd.d /var/lib/zabbix /var/lib/zabbix/enc /var/lib/zabbix/modules && \
    chown -R zabbix:root /etc/zabbix /var/lib/zabbix && \
    apk add --no-cache --upgrade 'busybox>=1.37.0-r35' 'busybox-binsh>=1.37.0-r35' 'ssl_client>=1.37.0-r35' && \
    apk add --no-cache ${RUN_PKGS} && \
    rm -rf /var/cache/apk/*

# Final container
FROM runtime
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="zabbix official customize" \
      url="https://www.zabbix.com/" \
      org.opencontainers.image.deprecated="true" \
      org.opencontainers.image.warning="Zabbix 5.4 is EOL (end of life); migrate to Zabbix 7.0 LTS"

# Environment
ENV TERM=xterm \
    ZBX_TYPE=agent \
    ZBX_OPT_TYPE=none \
	TZ="Asia/Tokyo"

# service running
STOPSIGNAL SIGTERM

# Expose
EXPOSE 10050/TCP

# Port check only: passive item queries from localhost are not in the default
# Server allowlist, so zabbix_get cannot be used for the health check.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD pidof zabbix_agentd >/dev/null || exit 1

WORKDIR /var/lib/zabbix

VOLUME ["/etc/zabbix/zabbix_agentd.d", "/var/lib/zabbix/enc", "/var/lib/zabbix/modules"]
COPY ["entrypoint.sh", "/usr/bin/"]
ENTRYPOINT ["/usr/bin/entrypoint.sh"]

# Fetch app and libraries from build image
COPY --from=build /tmp/root /
RUN chown -R zabbix:root /etc/zabbix \
    && chown -R zabbix:root /var/lib/zabbix \
    && chmod +x /usr/bin/entrypoint.sh \
    && ldconfig /

USER zabbix

# OCI image metadata
ARG MAJOR_VERSION=5.4
ARG VERSION=${MAJOR_VERSION}.0
LABEL org.opencontainers.image.title="Zabbix agent" \
      org.opencontainers.image.description="DEPRECATED: Zabbix 5.4 is EOL; migrate to Zabbix 7.0 LTS. Zabbix agent deployed on a monitoring target to monitor local resources and applications" \
      org.opencontainers.image.url="https://www.zabbix.com/" \
      org.opencontainers.image.source="https://github.com/zabbix/zabbix" \
      org.opencontainers.image.documentation="https://www.zabbix.com/documentation/5.4/en/manual/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
