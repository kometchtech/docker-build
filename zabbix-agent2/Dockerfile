# syntax=docker/dockerfile:1.8.0
# Pin the base image instead of using the mutable "latest" tag so builds are
# reproducible and Trivy's DS-0001 check is satisfied.
ARG ALPINE_VERSION=3.24

# Build stage
FROM alpine:${ALPINE_VERSION} AS builder
ARG VERSION=7.0.11
ARG ZBX_VERSION="7.0.11"
# 7.0.11 tag -> commit verified with:
# git ls-remote https://git.zabbix.com/scm/zbx/zabbix.git refs/tags/7.0.11
ARG ZBX_COMMIT="4f012901bf35a75f5a83755d73d974e198c02bda"

# Install build dependencies
RUN set -eux && \
    apk add --no-cache --virtual .build-deps autoconf automake g++ git make pcre-dev zlib-dev openssl-dev coreutils go linux-headers

# Fetch the exact tagged commit. The source URL is hardcoded so a build arg
# cannot redirect the build to an attacker-controlled repository. The pinned
# commit SHA is the content verification for this git-based source (there is no
# published tarball checksum for this fetch path).
WORKDIR /tmp/zabbix-src
RUN set -eux && \
    test "${VERSION}" = "${ZBX_VERSION}" \
        || { echo "ERROR: update ZBX_COMMIT for VERSION ${VERSION}" >&2; exit 1; } && \
    git init . && \
    git remote add origin https://git.zabbix.com/scm/zbx/zabbix.git && \
    git fetch --depth 1 origin "refs/tags/${VERSION}:refs/tags/${VERSION}" && \
    git checkout --detach "${ZBX_COMMIT}" && \
    test "$(git rev-parse HEAD)" = "${ZBX_COMMIT}"

# Build
RUN set -eux && \
    zabbix_revision=$(git rev-parse --short HEAD) && \
    sed -i "s/{ZABBIX_REVISION}/$zabbix_revision/g" src/go/pkg/version/version.go && \
    ./bootstrap.sh && \
    export CFLAGS="-fPIC -pie -Wl,-z,relro -Wl,-z,now" && \
    export GOPATH=/tmp/zabbix-src/go && \
    ./configure \
        --datadir=/usr/lib \
        --libdir=/usr/lib/zabbix \
        --prefix=/usr \
        --sysconfdir=/etc/zabbix \
        --enable-ipv6 \
        --enable-agent2 \
        --enable-agent \
        --with-openssl \
        --silent && \
    make -j"$(nproc)" -s && \
    # Prepare files for the final image
    mkdir -p /tmp/zabbix-install/usr/sbin && \
    mkdir -p /tmp/zabbix-install/usr/bin && \
    mkdir -p /tmp/zabbix-install/etc/zabbix && \
    cp src/go/bin/zabbix_agent2 /tmp/zabbix-install/usr/sbin/zabbix_agent2 && \
    cp src/zabbix_get/zabbix_get /tmp/zabbix-install/usr/bin/zabbix_get && \
    cp src/zabbix_sender/zabbix_sender /tmp/zabbix-install/usr/bin/zabbix_sender && \
    cp src/go/conf/zabbix_agent2.conf /tmp/zabbix-install/etc/zabbix/zabbix_agent2.conf

# Final image
FROM alpine:${ALPINE_VERSION}

ARG MAJOR_VERSION=7.0
ARG VERSION=7.0.11

ENV TERM=xterm

# ZBX_ALLOW_READONLY_CONFIG=1 is required when /etc/zabbix/zabbix_agent2.conf
# is read-only so that skipped security-default overrides are explicit.
# Create Zabbix user and directories
RUN set -eux && \
    addgroup -S -g 1000 zabbix && \
    adduser -S \
            -D -G zabbix \
            -u 999 \
            -h /var/lib/zabbix/ \
        zabbix && \
    mkdir -p /etc/zabbix && \
    mkdir -p /etc/zabbix/zabbix_agentd.d && \
    mkdir -p /var/lib/zabbix && \
    mkdir -p /var/lib/zabbix/enc && \
    mkdir -p /var/lib/zabbix/modules && \
    chown --quiet -R zabbix:root /var/lib/zabbix && \
    # Upgrade busybox/ssl_client bundled in the base image (CVE-2026-140044)
    apk add --no-cache --upgrade 'busybox>=1.37.0-r35' 'busybox-binsh>=1.37.0-r35' 'ssl_client>=1.37.0-r35' && \
    # Install runtime dependencies only
    apk add --no-cache --clean-protected tini bash pcre openssl coreutils iputils && \
    rm -rf /var/cache/apk/*

# Copy built binaries and config from builder stage
COPY --from=builder /tmp/zabbix-install/usr/sbin/zabbix_agent2 /usr/sbin/
COPY --from=builder /tmp/zabbix-install/usr/bin/zabbix_get /usr/bin/
COPY --from=builder /tmp/zabbix-install/usr/bin/zabbix_sender /usr/bin/
COPY --from=builder /tmp/zabbix-install/etc/zabbix/zabbix_agent2.conf /etc/zabbix/

# Configure permissions
RUN chown -R zabbix:zabbix /etc/zabbix/

EXPOSE 10050/TCP

STOPSIGNAL SIGTERM

# Port check only: passive item queries from localhost are not in the default
# Server allowlist, so zabbix_get cannot be used for the health check.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD nc -w 2 127.0.0.1 10050 </dev/null

WORKDIR /var/lib/zabbix

VOLUME ["/var/lib/zabbix/enc"]

COPY ["entrypoint.sh", "/usr/bin/"]
RUN chmod +x /usr/bin/entrypoint.sh

ENTRYPOINT ["/sbin/tini", "--", "/usr/bin/entrypoint.sh"]

USER zabbix

CMD ["/usr/sbin/zabbix_agent2", "--foreground", "-c", "/etc/zabbix/zabbix_agent2.conf"]

# Labels at the end to reduce the impact on multi-stage builds
LABEL org.opencontainers.image.title="Zabbix agent 2" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.url="https://zabbix.com/" \
      org.opencontainers.image.description="Zabbix agent 2 is deployed on a monitoring target to actively monitor local resources and applications" \
      org.opencontainers.image.licenses="GPL v2.0" \
      org.opencontainers.image.documentation="https://www.zabbix.com/documentation/${MAJOR_VERSION}/manual/installation/containers" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.source="https://git.zabbix.com/scm/zbx/zabbix.git"
