# ISC DHCP (EOL)

> The image runs as `dhcpd` with a file capability on port 547. With
> `no-new-privileges` or Kubernetes `allowPrivilegeEscalation: false`, grant
> `NET_BIND_SERVICE` at runtime (`--cap-add=NET_BIND_SERVICE`).
