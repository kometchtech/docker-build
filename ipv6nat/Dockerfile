# The container user needs the host Docker socket's group ID, e.g.
# docker run --group-add "$(stat -c %g /var/run/docker.sock)" ...
FROM alpine:3.22@sha256:49340b346798875b5592e5d420241f2f9cfba5f47e62ebb1446a1b34734e898f
LABEL MAINTAINER="kometchtech <kometch@gmail.com>"

ARG TARGETARCH
ENV DOCKER_IPV6NAT_VERSION v0.3.3

# SHA256 checksums of the official v0.3.3 release assets (computed from the
# release files themselves, not hardcoded guesses):
#   docker-ipv6nat.amd64   00332e73b32097c4958b98ac5736c833ab73dcffe11eba77b5c0df8ef26b8d29
#   docker-ipv6nat.aarch64 0e1a81cf303427dc391d316eef6c235d52876371ccd8e6b7a5ec7fa169114d8b
RUN apk add --no-cache --upgrade 'busybox>=1.37.0-r24' 'busybox-binsh>=1.37.0-r24' 'ssl_client>=1.37.0-r24' && \
    apk add --no-cache --update ip6tables curl libcap \
    && case "${TARGETARCH}" in \
         amd64) SUFFIX=amd64; SHA256=00332e73b32097c4958b98ac5736c833ab73dcffe11eba77b5c0df8ef26b8d29 ;; \
         arm64) SUFFIX=aarch64; SHA256=0e1a81cf303427dc391d316eef6c235d52876371ccd8e6b7a5ec7fa169114d8b ;; \
         *) echo "Unsupported architecture: ${TARGETARCH}" >&2; exit 1 ;; \
       esac \
    && curl -fsSL "https://github.com/robbertkl/docker-ipv6nat/releases/download/${DOCKER_IPV6NAT_VERSION}/docker-ipv6nat.${SUFFIX}" -o /docker-ipv6nat \
    && printf '%s  %s\n' "${SHA256}" /docker-ipv6nat | sha256sum -c - \
    && chmod 0755 /docker-ipv6nat \
    && addgroup -S ipv6nat \
    && adduser -S -G ipv6nat -H ipv6nat \
    && touch /run/xtables.lock \
    && chown ipv6nat:ipv6nat /run/xtables.lock \
    && setcap 'cap_net_admin,cap_net_raw=+ep' /docker-ipv6nat \
    && setcap 'cap_net_admin=+ep' /usr/sbin/xtables-nft-multi \
    && apk del --purge curl \
    && rm -rf /var/cache/apk/*

# This image needs CAP_NET_ADMIN and CAP_NET_RAW at runtime to install IPv6 NAT
# rules. Prefer granting only those capabilities (and file caps above) over
# running with full --privileged, unless the host setup truly requires it.
USER ipv6nat

# Liveness: confirm the NAT daemon is still running.
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s --retries=3 \
    CMD ["/bin/sh", "-c", "grep -l docker-ipv6nat /proc/[0-9]*/comm >/dev/null 2>&1"]

ENTRYPOINT ["/docker-ipv6nat"]
CMD ["--retry"]

# OCI image metadata
LABEL org.opencontainers.image.title="docker-ipv6nat" \
      org.opencontainers.image.description="IPv6 NAT container using docker-ipv6nat" \
      org.opencontainers.image.url="https://github.com/robbertkl/docker-ipv6nat" \
      org.opencontainers.image.source="https://github.com/robbertkl/docker-ipv6nat" \
      org.opencontainers.image.documentation="https://github.com/robbertkl/docker-ipv6nat" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${DOCKER_IPV6NAT_VERSION}"
