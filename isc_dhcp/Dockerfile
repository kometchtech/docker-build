# DEPRECATED / END OF LIFE: ISC DHCP is no longer maintained (final release
# 4.4.3-P1, Oct 2022; OMAPI security notice Oct 2026). Use the `kea` image
# published by this repository for new deployments. This image is kept only
# for legacy DHCPv6 deployments that cannot yet migrate.
FROM debian:stable-slim@sha256:a64d9dbf633e2a2503afac76be521dc25d9b5765150b30d31a3914d4ae969cab

ENV DEBIAN_FRONTEND=noninteractive
RUN apt-get update -qq \
    && apt-get install -y --no-install-recommends isc-dhcp-server libcap2-bin \
    && rm -rf /var/lib/apt/lists/* \
    && (id dhcpd >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin dhcpd) \
    && mkdir -p /var/lib/dhcp /var/lib/dhcpd /etc/dhcp \
    && touch /var/lib/dhcp/dhcpd.leases /var/lib/dhcp/dhcpd6.leases \
             /var/lib/dhcpd/dhcpd.leases /var/lib/dhcpd/dhcpd6.leases \
    && chown -R dhcpd:dhcpd /var/lib/dhcp /var/lib/dhcpd \
    && setcap 'cap_net_bind_service=+ep' /usr/sbin/dhcpd

WORKDIR /etc/dhcp
USER dhcpd
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 CMD ["/bin/sh", "-c", "grep -l dhcpd /proc/[0-9]*/comm >/dev/null 2>&1"]
CMD ["dhcpd", "-6", "--no-pid", "-f", "-cf", "/etc/dhcp/dhcpd.conf", "eth0"]

# OCI image metadata
LABEL org.opencontainers.image.title="ISC DHCP Server (DEPRECATED - EOL)" \
      org.opencontainers.image.description="DEPRECATED / END OF LIFE: ISC DHCP is unmaintained (final 4.4.3-P1, Oct 2022; OMAPI attack notice Oct 2026). Migrate to the 'kea' image from this repository. Legacy DHCPv6 server container only." \
      org.opencontainers.image.url="https://www.isc.org/dhcp/" \
      org.opencontainers.image.documentation="https://www.isc.org/dhcp/ (EOL); migrate to kea: https://github.com/kometchtech/docker-build/tree/master/kea" \
      org.opencontainers.image.authors="kometchtech <kometch@gmail.com>"
