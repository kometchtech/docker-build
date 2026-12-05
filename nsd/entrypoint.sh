#!/bin/bash
set -e

# Function to update DNS zone files
update_zones() {
    for zone in /etc/nsd/zones/*.zone; do
        if [ -f "$zone" ]; then
            zone_name=$(basename "$zone" .zone)
            nsd-control reload "$zone_name"
        fi
    done
}

# Only root can change ownership/permissions. The image build pre-creates and
# chowns the runtime directories, so this is a no-op when running as the nsd user.
if [ "$(id -u)" = '0' ]; then
    # Do not touch /etc/nsd itself: it may be a read-only config mount.
    chown -R nsd:nsd /var/cache/nsd /var/run/nsd /etc/nsd/zones
    chmod 0755 /var/cache/nsd /var/run/nsd /etc/nsd/zones
    chmod 1777 /tmp

    # Create nsd working directory with proper permissions
    mkdir -p /var/cache/nsd/nsd-xfr
    chown nsd:nsd /var/cache/nsd/nsd-xfr
    chmod 0755 /var/cache/nsd/nsd-xfr
fi

# Generate remote-control credentials in the writable cache directory and
# build a wrapper config that redirects the compiled-in /etc/nsd paths. This
# lets a read-only or root-owned /etc/nsd config mount work without changes.
setup_remote_control() {
    local cfg="/var/cache/nsd/nsd.conf.runtime"

    if [ ! -f /var/cache/nsd/nsd_server.key ]; then
        nsd-control-setup -d /var/cache/nsd >/dev/null 2>&1 \
            || echo "Warning: could not create NSD control credentials in /var/cache/nsd" >&2
    fi

    mkdir -p /var/cache/nsd/zones
    if [ "$(id -u)" = "0" ]; then
        chown nsd:nsd /var/cache/nsd/zones
    fi

    # Work on a copy so we can merge values into existing clauses instead of
    # emitting duplicate server:/remote-control: blocks.
    cp /etc/nsd/nsd.conf "${cfg}"

    if [ ! -d /etc/nsd/zones ]; then
        if grep -qE '^[[:space:]]*zonesdir:' "${cfg}"; then
            sed -i -E 's|^([[:space:]]*)zonesdir:.*|\1zonesdir: "/var/cache/nsd/zones"|' "${cfg}"
        elif grep -q '^server:' "${cfg}"; then
            sed -i '/^server:/a\    zonesdir: "/var/cache/nsd/zones"' "${cfg}"
        else
            printf '\nserver:\n    zonesdir: "/var/cache/nsd/zones"\n' >> "${cfg}"
        fi
    fi

    if grep -qE '^[[:space:]]*server-key-file:' "${cfg}"; then
        sed -i -E 's|^([[:space:]]*)server-key-file:.*|\1server-key-file: "/var/cache/nsd/nsd_server.key"|' "${cfg}"
        sed -i -E 's|^([[:space:]]*)server-cert-file:.*|\1server-cert-file: "/var/cache/nsd/nsd_server.pem"|' "${cfg}"
        sed -i -E 's|^([[:space:]]*)control-key-file:.*|\1control-key-file: "/var/cache/nsd/nsd_control.key"|' "${cfg}"
        sed -i -E 's|^([[:space:]]*)control-cert-file:.*|\1control-cert-file: "/var/cache/nsd/nsd_control.pem"|' "${cfg}"
    else
        awk '/^remote-control:/ && !done {
                print
                print "    server-key-file: \"/var/cache/nsd/nsd_server.key\""
                print "    server-cert-file: \"/var/cache/nsd/nsd_server.pem\""
                print "    control-key-file: \"/var/cache/nsd/nsd_control.key\""
                print "    control-cert-file: \"/var/cache/nsd/nsd_control.pem\""
                done=1; next
             }
             { print }' "${cfg}" > "${cfg}.tmp" && mv "${cfg}.tmp" "${cfg}"
    fi
}

setup_remote_control

# If command starts with an option, prepend nsd with full path
if [ "${1#-}" != "$1" ]; then
    set -- /usr/local/sbin/nsd "$@"
fi

# If the command is nsd (without path), use full path
if [ "$1" = 'nsd' ]; then
    shift
    set -- /usr/local/sbin/nsd "$@"
fi

# Use the wrapper config when the default config path is requested.
args=()
for arg in "$@"; do
    if [ "${arg}" = "/etc/nsd/nsd.conf" ]; then
        arg="/var/cache/nsd/nsd.conf.runtime"
    fi
    args+=("${arg}")
done
set -- "${args[@]}"

# Run command with exec to replace shell with the command
exec "$@"
