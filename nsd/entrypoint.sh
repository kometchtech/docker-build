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
    # A persisted runtime config may have been restored to a read-only
    # source mode; make it writable before rebuilding it each start.
    chmod u+w "${cfg}" 2>/dev/null || true
    cp /etc/nsd/nsd.conf "${cfg}"

    # The copy lives in /var/cache/nsd, but included files (TSIG keys, zone
    # definitions, ACLs) are mounted under /etc/nsd. Resolve relative paths.
    chroot_dir=$(sed -nE 's|^[[:space:]]*chroot:[[:space:]]*"([^"]*)".*|\1|p' "${cfg}" | head -1)
    include_prefix="${chroot_dir}/etc/nsd"
    sed -i -E 's|^([[:space:]]*include:[[:space:]]*)"([^/][^"]*)"|\1"'"${include_prefix}"'/\2"|' "${cfg}"

    if [ ! -d /etc/nsd/zones ]; then
        if grep -qE '^[[:space:]]*zonesdir:' "${cfg}"; then
            sed -i -E 's|^([[:space:]]*)zonesdir:.*|\1zonesdir: "/var/cache/nsd/zones"|' "${cfg}"
        elif grep -q '^server:' "${cfg}"; then
            sed -i '/^server:/a\    zonesdir: "/var/cache/nsd/zones"' "${cfg}"
        else
            printf '\nserver:\n    zonesdir: "/var/cache/nsd/zones"\n' >> "${cfg}"
        fi
    fi

    # Replace directives that exist and collect the ones that are missing.
    missing=""
    for pair in \
        "server-key-file:/var/cache/nsd/nsd_server.key" \
        "server-cert-file:/var/cache/nsd/nsd_server.pem" \
        "control-key-file:/var/cache/nsd/nsd_control.key" \
        "control-cert-file:/var/cache/nsd/nsd_control.pem"; do
        key="${pair%%:*}"
        value="${pair#*:}"
        if grep -qE "^[[:space:]]*${key}:" "${cfg}"; then
            sed -i -E "s|^([[:space:]]*)${key}:.*|\1${key}: \"${value}\"|" "${cfg}"
        else
            missing="${missing}    ${key}: \"${value}\"\n"
        fi
    done

    if [ -n "${missing}" ]; then
        printf '%b' "${missing}" > "${cfg}.add"
        if grep -q '^remote-control:' "${cfg}"; then
            awk -v addfile="${cfg}.add" '
                !done && /^remote-control:/ {
                    print
                    while ((getline line < addfile) > 0) print line
                    close(addfile)
                    done=1; next
                }
                { print }' "${cfg}" > "${cfg}.tmp" && mv "${cfg}.tmp" "${cfg}"
        else
            printf '\nremote-control:\n' >> "${cfg}"
            printf '    control-enable: yes\n    control-interface: 127.0.0.1\n    control-port: 8952\n' >> "${cfg}"
            cat "${cfg}.add" >> "${cfg}"
        fi
        rm -f "${cfg}.add"
    fi

    # The copy may contain TSIG secrets: keep the source file permissions
    # after all rewrites so secrets are not exposed on the cache volume.
    chmod --reference=/etc/nsd/nsd.conf "${cfg}" 2>/dev/null || chmod 0600 "${cfg}"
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
