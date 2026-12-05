# 1st build 
FROM golang:alpine as build

# https://golang.org/doc/install/source#environment
ARG TARGETARCH
ENV CGO_ENABLED 0
ENV GOOS linux
ENV GOARCH ${TARGETARCH}
ARG VERSION="0.16.4"
# Full commit SHA for tag v0.16.4. Fetch by SHA rather than the mutable tag.
ARG GLIDER_COMMIT="0d75bbda7ec9a7480a5a92c85751b667fd7c6833"
WORKDIR /go/src/github.com/nadoo/
RUN apk add --update --no-cache git build-base libcap-setcap
WORKDIR /go/src/github.com/nadoo/glider
RUN git init \
    && git remote add origin https://github.com/nadoo/glider.git \
    && git fetch --depth 1 origin "${GLIDER_COMMIT}" \
    && git checkout --detach FETCH_HEAD \
    && test "$(git rev-parse HEAD)" = "${GLIDER_COMMIT}" \
    && go build -v -ldflags="-s -w" \
    && chmod 0755 glider \
    && chmod 0644 config/glider.conf.example \
    && setcap cap_net_bind_service=+ep /go/src/github.com/nadoo/glider/glider

# 2nd build
FROM alpine:3.24 AS runtime

# Install runtime dependencies
RUN apk --no-cache add tzdata zip ca-certificates

# final build
FROM scratch
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      arch="multi-arch" \
      description="glider is a forward proxy with multiple protocols support, \
        and also a dns forwarding server with ipset management features(like dnsmasq)." \
      url="https://github.com/nadoo/glider"

# Environmet
ENV TZ Asia/Tokyo

# export DNS over UDP & TCP

# command
CMD ["/glider", "-config", "/etc/glider/glider.conf"]

# Multi stage build
WORKDIR /etc/glider/
COPY --from=runtime /etc/ssl/certs/ca-certificates.crt /etc/ssl/certs/
COPY --from=build /go/src/github.com/nadoo/glider/config/glider.conf.example /etc/glider/glider.conf
COPY --from=build /go/src/github.com/nadoo/glider/glider /glider

# Scratch image: no shell or probe binary is available, so declare the absence
# of a health check explicitly.
HEALTHCHECK NONE

# The binary carries cap_net_bind_service from the builder so the numeric UID
# below can bind privileged ports; the config is mode 0644 (world-readable).
USER 65532:65532


# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="glider" \
      org.opencontainers.image.description="glider is a forward proxy with multiple protocols support, and also a DNS forwarding server with ipset management features." \
      org.opencontainers.image.url="https://github.com/nadoo/glider" \
      org.opencontainers.image.source="https://github.com/nadoo/glider" \
      org.opencontainers.image.documentation="https://github.com/nadoo/glider" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
