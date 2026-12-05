# syntax=docker/dockerfile:1.8.0
# Multi-stage build for Knot Resolver
# Stage 1: Build environment
FROM debian:stable AS build

# Build arguments
ARG VERSION=6.0.11
# Published commit for each supported release tag (GitLab API). Submodule
# revisions are pinned by the gitlinks in this commit.
ARG KNOT_RESOLVER_COMMIT=""
ARG BUILD_PKGS="build-essential apt-transport-https ca-certificates wget pipx devscripts mkdocs git"

# Install build dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
    apt-get -qqq -y install --no-install-recommends ${BUILD_PKGS} && \
    pipx install "apkg==1.0.0" && \
    # Add Knot Resolver repository
    wget -O /usr/share/keyrings/cznic-labs-pkg.gpg https://pkg.labs.nic.cz/gpg && \
    echo "deb [signed-by=/usr/share/keyrings/cznic-labs-pkg.gpg] https://pkg.labs.nic.cz/knot-resolver trixie main" \
        > /etc/apt/sources.list.d/cznic-labs-knot-resolver.list && \
    apt-get update -qq

# Clone the release tag; submodule commits come from the tag's gitlinks.
RUN git clone -b "v${VERSION}" --depth=1 --recurse-submodules --shallow-submodules \
        https://gitlab.nic.cz/knot/knot-resolver.git /source

WORKDIR /source

# Verify the checked-out release commit, then build packages. The upstream
# user/group setting (knot-resolver) is intentionally left untouched.
RUN set -eu; \
    export PATH="$PATH:/root/.local/bin"; \
    git submodule update --init --recursive --depth=1; \
    case "${KNOT_RESOLVER_COMMIT}:${VERSION}" in \
        :6.0.11) expected="0837cfa7c882451bdccf98803b0fdda85703bf1a" ;; \
        :6.5.1) expected="dc7030fd6bf93e22feb52f8956477f8c55626441" ;; \
        :*) echo "No pinned commit for VERSION=${VERSION}; set KNOT_RESOLVER_COMMIT" >&2; exit 1 ;; \
        *) expected="${KNOT_RESOLVER_COMMIT}" ;; \
    esac; \
    actual=$(git rev-parse HEAD); \
    if [ "${actual}" != "${expected}" ]; then \
        echo "Unexpected knot-resolver commit: ${actual} (expected ${expected})" >&2; exit 1; \
    fi; \
    sed 's/unit_tests=enabled/unit_tests=disabled/g' -i distro/pkg/deb/rules; \
    sed -e '/unit_tests=disabled/a -Ddoc=disabled \' -i distro/pkg/deb/rules; \
    git config --global user.name 'Docker Build' \
    && git config --global user.email docker-build@knot-resolver \
    && git add -A && git commit -m TMP; \
    /root/.local/bin/apkg build-dep -y && \
    /root/.local/bin/apkg build

# Runtime environment
FROM debian:stable-slim AS runtime

# Tini may not be PID 1 when an outer init is used; enable subreaping.
ENV TINI_SUBREAPER=1

# Define VERSION again as ARGs don't persist across build stages
ARG VERSION=6.0.11

# Install minimal dependencies (tini supervises the entrypoint, libcap2-bin
# grants the bind capability, dnsutils supports the health check)
RUN DEBIAN_FRONTEND=noninteractive apt-get update -qq && \
    apt-get -qqq -y install --no-install-recommends \
        apt-transport-https ca-certificates tini libcap2-bin dnsutils && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Copy repository configuration from build stage
COPY --from=build \
    /usr/share/keyrings/cznic-labs-pkg.gpg \
    /usr/share/keyrings/cznic-labs-pkg.gpg
COPY --from=build \
    /etc/apt/sources.list.d/cznic-labs-knot-resolver.list \
    /etc/apt/sources.list.d/cznic-labs-knot-resolver.list

# Copy built packages from build stage
COPY --from=build /source/pkg/pkgs/debian-13 /pkg

# Install resolver and clean up
RUN apt-get update -qq && \
    apt-get install -y --no-install-recommends /pkg/*/*.deb && \
    rm -r /pkg && \
    apt-get remove -y -qq curl gnupg2 && \
    apt-get autoremove -y && \
    apt-get clean && \
    rm -rf /var/lib/apt/lists/*

# Create the unprivileged runtime user if the package did not, prepare the
# config/cache directories and grant only the capability needed for port 53.
RUN set -eu; \
    getent group knot-resolver >/dev/null && groupmod -g 997 knot-resolver || groupadd -r -g 997 knot-resolver; \
    getent passwd knot-resolver >/dev/null && usermod -u 997 -g 997 knot-resolver \
        || useradd -r -u 997 -g 997 -d /var/cache/knot-resolver -s /sbin/nologin knot-resolver; \
    mkdir -p /etc/knot-resolver /var/cache/knot-resolver /run/knot-resolver /var/lib/knot-resolver; \
    chown -R knot-resolver:knot-resolver \
        /etc/knot-resolver /var/cache/knot-resolver /run/knot-resolver /var/lib/knot-resolver; \
    setcap 'cap_net_bind_service=+ep' /usr/sbin/kresd

# Copy configuration (owned by the runtime user so it stays writable)
COPY --from=build --chown=knot-resolver:knot-resolver \
    /source/etc/config/config.example.docker.yaml /etc/knot-resolver/config.yaml

# Copy entrypoint script
COPY entrypoint.sh /usr/local/bin/entrypoint.sh
RUN chmod +x /usr/local/bin/entrypoint.sh

ENV PATH="/usr/sbin:/usr/bin:/sbin:/bin"

# Expose ports for DNS, DoT, DoH and management
EXPOSE 53/udp 53/tcp 443/tcp 853/tcp 5000/tcp

# Create volumes for configuration and cache
VOLUME /etc/knot-resolver
VOLUME /var/cache/knot-resolver

HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
    CMD ["dig", "+short", "+time=2", "+tries=1", "@127.0.0.1", ".", "SOA"]

WORKDIR /etc/knot-resolver

USER knot-resolver

# Set entrypoint and default command
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
CMD ["-c", "/etc/knot-resolver/config.yaml"]

# Add labels at the end to minimize rebuild impact in multi-stage builds
LABEL cz.knot-resolver.vendor="cz.nic" \
      maintainer="kometch@gmail.com" \
      org.opencontainers.image.version="${VERSION}" \
      org.opencontainers.image.description="Knot Resolver - caching full resolver implementation"
