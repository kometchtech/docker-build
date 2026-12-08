# syntax=docker/dockerfile:1.8.0
# Multi-architecture and multi-stage build for CoreDNS

# Build stage. The CoreDNS Makefile pins GOTOOLCHAIN to the exact version in
# .go-version of the release being built, so keep this tag in sync with it.
FROM golang:1.27.3 AS builder

# Build arguments
ARG VERSION
ARG COMMON_BUILD_PKGS="git ca-certificates"
# CoreDNS builds with CGO_ENABLED=0; libcap2-bin is only needed for setcap.
ARG BUILD_PKGS="libcap2-bin"

# Build statically linked (no CGO dependencies)
ENV CGO_ENABLED=0

# Install build dependencies
RUN DEBIAN_FRONTEND=noninteractive apt-get -qqq update && \
    apt-get install -y --no-install-recommends ${COMMON_BUILD_PKGS} ${BUILD_PKGS} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Setup workspace
WORKDIR /go/src

# Clone CoreDNS repository with specific version tag
RUN git clone -b v${VERSION} --depth 1 https://github.com/coredns/coredns.git /go/src/github.com/coredns/coredns/

# Build CoreDNS. Grant only CAP_NET_BIND_SERVICE on the binary so the nonroot
# runtime can listen on port 53 without root privileges.
WORKDIR /go/src/github.com/coredns/coredns
RUN make -j"$(nproc)" \
    && setcap 'cap_net_bind_service=+ep' /go/src/github.com/coredns/coredns/coredns \
    && rm -rf man/ test/ doc/

# Runtime stage
FROM gcr.io/distroless/static-debian13:nonroot

# Environment
ENV TZ=Asia/Tokyo

# CoreDNS reads its Corefile from the working directory. No Corefile is baked
# into the image: mount one read-only at /Corefile,
# e.g. docker run -v "$(pwd)/Corefile:/Corefile:ro" ...
WORKDIR /

# Publish ports for DNS over UDP & TCP
EXPOSE 53/TCP 53/UDP 443/TCP 443/UDP

# Copy the CoreDNS binary (with its file capability from the build stage)
COPY --from=builder /go/src/github.com/coredns/coredns/coredns /coredns

# Distroless images have no shell (and no curl/wget) to run a probe, and the
# coredns binary has no health-check subcommand. Declare that explicitly.
HEALTHCHECK NONE
USER nonroot:nonroot

# Set entrypoint
ENTRYPOINT ["/coredns"]

# Labels (placed at the end to minimize impact on build caching)
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="CoreDNS (written in Go) chains plugins. Each plugin performs a DNS function." \
      url="https://github.com/coredns/coredns"


# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="CoreDNS" \
      org.opencontainers.image.description="CoreDNS (written in Go) chains plugins. Each plugin performs a DNS function." \
      org.opencontainers.image.url="https://github.com/coredns/coredns" \
      org.opencontainers.image.source="https://github.com/coredns/coredns" \
      org.opencontainers.image.documentation="https://coredns.io/manual/toc/" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
