# syntax=docker/dockerfile:1.8.0

# Common build stage with shared dependencies
FROM rust:1.100 AS common_build

# Common build dependencies including base tools
ARG COMMON_BUILD="clang lld cmake ninja-build python3-yaml python3-pip python3-venv jq patchelf"
ARG CC=clang
ARG CXX=clang++

# Set up Python venv with meson
RUN apt-get update -qq \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ${COMMON_BUILD} \
    && python3 -m venv /opt/venv \
    && /opt/venv/bin/pip install --no-cache-dir 'meson>=1.3.0' 'pyyaml' \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* \
    && mkdir -p /usr/src /tmp/root/etc/dnsdist /build /h2o /quiche

# Setup env
ENV PATH="/opt/venv/bin:$PATH"
ENV CC=clang
ENV CXX=clang++

# Quiche build stage
FROM common_build AS quiche-build

ARG QUICHE_VERSION=0.29.3

# Upstream quiche releases do not publish a checksum file for the GitHub
# source tarball, so there is no official digest to verify against here.
# Download and build quiche
WORKDIR /quiche
RUN curl -SL "https://github.com/cloudflare/quiche/archive/refs/tags/${QUICHE_VERSION}.tar.gz" -o quiche.tar.gz \
    && tar xf quiche.tar.gz --strip-components=1 \
    && rm quiche.tar.gz \
    # Disable SONAME in the quiche shared library
    && sed -i 's/ffi = \["dep:cdylib-link-lines"\]/ffi = \[\]/' quiche/Cargo.toml \
    && sed -i 's,cdylib_link_lines::metabuild();,//cdylib_link_lines::metabuild();,' quiche/src/build.rs \
    && RUST_BACKTRACE=1 cargo build --release --no-default-features --features ffi,boringssl-boring-crate --package quiche \
    # Handle SONAME if present (debian specific)
    && if objdump -p target/release/libquiche.so 2>/dev/null | grep -F -q SONAME; then \
         patchelf --set-soname libdnsdist-quiche.so target/release/libquiche.so; \
       fi \
    && mkdir -p /opt/include /opt/lib \
    && install -m644 quiche/include/quiche.h /opt/include/ \
    && install -m644 target/release/libquiche.so /opt/lib/libdnsdist-quiche.so \
    && strip /opt/lib/libdnsdist-quiche.so

# Create quiche pkg-config file
RUN mkdir -p /opt/lib/pkgconfig && \
    echo "Name: quiche" > /opt/lib/pkgconfig/quiche.pc && \
    echo "Description: quiche library" >> /opt/lib/pkgconfig/quiche.pc && \
    echo "URL: https://github.com/cloudflare/quiche" >> /opt/lib/pkgconfig/quiche.pc && \
    echo "Version: ${QUICHE_VERSION}" >> /opt/lib/pkgconfig/quiche.pc && \
    echo "Cflags: -I/opt/include" >> /opt/lib/pkgconfig/quiche.pc && \
    echo "Libs: -L/opt/lib -ldnsdist-quiche" >> /opt/lib/pkgconfig/quiche.pc && \
    ls -la /opt/lib/ && \
    ls -la /opt/include/ && \
    cat /opt/lib/pkgconfig/quiche.pc

# Main build stage
FROM common_build AS build

# Build version argument
ARG VERSION
ARG LUAVER=lua5.3

# Additional build dependencies
ARG BUILD_PKGS="pkgconf libboost-all-dev libsodium-dev libprotobuf-c-dev libre2-dev libsnmp-dev \
               libedit-dev libssl-dev libnghttp2-dev libgnutls28-dev libxdp-dev libbpf-dev ca-certificates libfstrm-dev \
               libcap-dev libcap2-bin libyaml-cpp-dev libcdb-dev liblmdb-dev libluajit-5.1-dev pkg-config equivs"

# Install additional dev packages
RUN apt-get update -qq \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ${BUILD_PKGS} \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends lib${LUAVER}-dev \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Copy pre-built dependencies
COPY --from=quiche-build /opt/lib /opt/lib
COPY --from=quiche-build /opt/include /opt/include

# Download dnsdist source.
# PowerDNS publishes detached OpenPGP signatures (.asc/.sig) for this tarball
# but no checksum file, so there is no digest to verify without pinning the
# signing key; no hash is invented here.
RUN curl -SL "https://downloads.powerdns.com/releases/dnsdist-${VERSION}.tar.xz" -o dnsdist.tar.xz \
    && tar xf dnsdist.tar.xz --strip-components=1 -C /usr/src \
    && rm dnsdist.tar.xz \
    && groupadd _dnsdist \
    && useradd -g _dnsdist -s /dev/null -d /etc _dnsdist

# Apply patches for compatibility
RUN if grep -q "license_files" /usr/src/meson.build; then \
      sed -i 's/license_files: \[[^]]*\]//' /usr/src/meson.build; \
    fi \
    && if [ -f /usr/src/meson/quiche/meson.build ]; then \
      sed -i 's/bool(opt)/opt.enabled()/' /usr/src/meson/quiche/meson.build; \
    fi

# Build Env
ARG DNSDIST_LDFLAGS="-latomic -fuse-ld=lld -Wl,--build-id=sha1 -ldl -L/opt/lib"
ARG DNSDIST_CPPFLAGS="-I/opt/include"

# Build dnsdist with meson
WORKDIR /usr/src
RUN BUILDDIR=$(mktemp -d) \
    && ARCH=$(dpkg --print-architecture) \
    && export PKG_CONFIG_PATH=/opt/lib/pkgconfig:/usr/lib/pkgconfig:/usr/lib/${ARCH}-linux-gnu/pkgconfig \
    && export CARGO_TARGET_DIR=/tmp/cargo-target \
    && pkg-config --cflags --libs quiche || true \
    && meson setup ${BUILDDIR} \
      --prefix=/usr/local \
      --sysconfdir=/etc/dnsdist \
      --localstatedir=/var \
      -Dc_args="${DNSDIST_CPPFLAGS}" \
      -Dcpp_args="${DNSDIST_CPPFLAGS}" \
      -Dc_link_args="${DNSDIST_LDFLAGS}" \
      -Dcpp_link_args="${DNSDIST_LDFLAGS}" \
      -Dlua=auto \
      -Db_lto=true \
      -Db_lto_mode=thin \
      -Db_pie=true \
      -Ddns-over-https=enabled \
      -Ddns-over-quic=enabled \
      -Ddns-over-http3=enabled \
      -Ddns-over-tls=enabled \
      -Ddnscrypt=enabled \
      -Ddnstap=enabled \
      -Debpf=enabled \
      -Dtls-gnutls=enabled \
      -Dsnmp=enabled \
      -Dlibcap=enabled \
      -Dlibsodium=enabled \
      -Dre2=enabled \
      -Dsystemd-service=disabled \
      -Dxsk=enabled \
      -Dquiche=enabled \
      -Dyaml=enabled \
    && meson compile -C ${BUILDDIR} \
    && meson install -C ${BUILDDIR} --destdir=/tmp/root \
    && strip /tmp/root/usr/local/bin/* \
    && rm -rf /tmp/root/lib \
    && rm -rf /tmp/root/usr/local/share/man/* \
    && rm -rf /tmp/root/usr/local/share/doc/* \
    && rm -rf ${BUILDDIR} /tmp/cargo-target

# Allow the unprivileged runtime user to bind privileged ports (53, 443, 853)
RUN setcap 'cap_net_bind_service=+ep' /tmp/root/usr/local/bin/dnsdist \
    && getcap /tmp/root/usr/local/bin/dnsdist

# Generate runtime dependencies information
WORKDIR /tmp
RUN mkdir -p /tmp/root/tmp && mkdir debian && \
    echo 'Source: docker-deps-for-dnsdist' > debian/control && \
    dpkg-shlibdeps /tmp/root/usr/local/bin/dnsdist && \
    sed 's/^shlibs:Depends=/Depends: /' debian/substvars >> debian/control && \
    equivs-build debian/control && \
    dpkg-deb -I equivs-dummy_1.0_all.deb && \
    cp equivs-dummy_1.0_all.deb /tmp/root/tmp/

# Runtime stage
FROM debian:stable-slim AS runtime

# Copy files from build stage
COPY --from=build /tmp/root/ /
COPY --from=build /opt /opt
RUN chmod 1777 /tmp # FIXME: better not use /build/tmp for equivs at all

# Install runtime dependencies
ARG RUN_PKGS="tini libcap2-bin ca-certificates"

RUN apt-get update -qq \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ${RUN_PKGS} \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends /tmp/equivs-dummy_1.0_all.deb \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/* /tmp/equivs-dummy_1.0_all.deb \
    && groupadd _dnsdist \
    && useradd -g _dnsdist -s /dev/null -d /etc _dnsdist \
    && mkdir -p /opt/lib /etc/dnsdist /var/log/dnsdist \
    && chown -R _dnsdist:_dnsdist /etc/dnsdist /var/log/dnsdist

# Final stage
FROM runtime

# Environment
ENV TZ=Asia/Tokyo

# Copy files from build stage
COPY entrypoint.sh /usr/local/bin/

# Configure dynamic libraries
RUN echo "/opt/lib" > /etc/ld.so.conf.d/opt.conf && \
    ldconfig

# Set up working directory and permissions.
# Re-apply the capability after COPY in case file xattrs were dropped.
WORKDIR /etc/dnsdist
RUN chmod 1777 /tmp \
    && chmod +x /usr/local/bin/entrypoint.sh \
    && setcap 'cap_net_bind_service=+ep' /usr/local/bin/dnsdist \
    && getcap /usr/local/bin/dnsdist

# Publish ports
EXPOSE 53/tcp 53/udp 443/tcp 853/tcp 8083/tcp 8443/tcp 8443/udp

# Service running
STOPSIGNAL SIGTERM

# Health check (shell form: the exec form cannot interpret `|| exit 1`)
HEALTHCHECK CMD dnsdist -e 'showVersion()' || exit 1

# Entrypoint. No -u/-g here: the container already runs as _dnsdist.
ENTRYPOINT ["/usr/bin/tini", "--", "/usr/local/bin/entrypoint.sh"]
CMD ["dnsdist", "--supervised", "--disable-syslog"]

# Run unprivileged; cap_net_bind_service on the binary permits low-port binding.
USER _dnsdist

# Labels placed at end to minimize impact on build caching
LABEL maintainer="kometchtech <kometch@gmail.com>" \
      description="dnsdist is a highly DNS-, DoS- and abuse-aware loadbalancer. \
                  Its goal in life is to route traffic to the best server, delivering top \
                  performance to legitimate users while shunting or blocking abusive traffic." \
      url="https://dnsdist.org/"

# OCI image metadata
ARG VERSION
LABEL org.opencontainers.image.title="dnsdist" \
      org.opencontainers.image.description="dnsdist is a highly DNS-, DoS- and abuse-aware loadbalancer." \
      org.opencontainers.image.url="https://dnsdist.org/" \
      org.opencontainers.image.source="https://github.com/PowerDNS/pdns" \
      org.opencontainers.image.documentation="https://dnsdist.org/index_TOC.html" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>" \
      org.opencontainers.image.version="${VERSION}"
