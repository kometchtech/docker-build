# syntax=docker/dockerfile:1.8.0

# Build stage
FROM golang:alpine AS builder

# Set build arguments
ARG VERSION=""

# Set build environment
ENV CGO_ENABLED=0 GOOS=linux

# Install git, tzdata and setcap (libcap-utils)
RUN apk add --no-cache git tzdata libcap-utils

# Clone repository.
# Upstream has no 2.2.21 git tag (verified with git ls-remote --tags: the newest
# release tag is 2.1.21, commit 8b5fd43c2261519515c672e80f269f74052f0481), so a
# SHA pin for VERSION 2.2.21 does not exist; keep the tag-based clone until the
# version is reconciled with upstream.
WORKDIR /src
RUN git clone -b ${VERSION} --depth=1 https://github.com/DNSCrypt/dnscrypt-proxy .

# Build the application with cache mount for faster builds.
# CAP_NET_BIND_SERVICE is granted on the binary so the nonroot runtime can
# listen on port 53 without root privileges.
WORKDIR /src/dnscrypt-proxy
RUN --mount=type=cache,target=/root/.cache/go-build \
    go build -v -tags "osusergo netgo" \
             -ldflags '-extldflags "-static -s -w"' \
             -o /go/bin/dnscrypt-proxy \
    && setcap 'cap_net_bind_service=+ep' /go/bin/dnscrypt-proxy

# Final stage
FROM gcr.io/distroless/static-debian13:nonroot

# Environment variables
ENV PATH="/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin" \
    TZ=Asia/Tokyo

# Expose DNS ports
EXPOSE 53/TCP 53/UDP

# Copy binary and config files from builder. The example config caches resolver
# lists in its working directory, so make that directory writable by nonroot.
COPY --from=builder /go/bin/dnscrypt-proxy /
COPY --from=builder --chown=65532:65532 /src/dnscrypt-proxy/example-* /etc/dnscrypt-proxy/

# Set working directory
WORKDIR /etc/dnscrypt-proxy/

USER nonroot:nonroot

# Define default command
CMD ["/dnscrypt-proxy", "-config", "/etc/dnscrypt-proxy/example-dnscrypt-proxy.toml"]

# Add metadata labels (at the end to minimize layer impact)
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="A flexible DNS proxy, with support for modern encrypted DNS protocols such as DNSCrypt v2 and DNS-over-HTTP/2." \
      url="https://github.com/jedisct1/dnscrypt-proxy"

# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="dnscrypt-proxy" \
      org.opencontainers.image.description="A flexible DNS proxy, with support for modern encrypted DNS protocols such as DNSCrypt v2 and DNS-over-HTTP/2." \
      org.opencontainers.image.url="https://github.com/jedisct1/dnscrypt-proxy" \
      org.opencontainers.image.source="https://github.com/DNSCrypt/dnscrypt-proxy" \
      org.opencontainers.image.documentation="https://dnscrypt.info/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
