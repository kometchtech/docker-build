#!/usr/bin/env bash

set -eo pipefail

ETC="/etc/unbound"
BOOTSTRAP="/usr/share/unbound/bootstrap"

# Function to log messages
log() {
    echo "[$(date +'%Y-%m-%d %H:%M:%S')] $*"
}

# Copy build-time generated files into the config directory. Everything is
# local: no downloads and no root-only setup at container runtime.
install_bootstrap() {
    local src dst

    # Root hints and trust anchor are pre-baked into the image.
    for name in named.root root.key; do
        src="${BOOTSTRAP}/${name}"
        dst="${ETC}/${name}"
        if [ -f "${src}" ] && [ ! -e "${dst}" ]; then
            if cp "${src}" "${dst}" 2>/dev/null; then
                chmod 0640 "${dst}" 2>/dev/null || :
                log "Installed ${name} from image bootstrap data"
            else
                log "Warning: could not install ${name}; /etc/unbound may be read-only"
            fi
        fi
    done

    # Generate unique control credentials on first start under /var/lib/unbound,
    # which is owned by unbound at build time. /etc/unbound may be read-only or
    # root-owned, so no control credentials are written there.
    if [ ! -f /var/lib/unbound/unbound_server.key ]; then
        if unbound-control-setup -d /var/lib/unbound >/dev/null 2>&1; then
            log "Generated unbound-control credentials in /var/lib/unbound"
        else
            log "Warning: could not generate unbound-control credentials in /var/lib/unbound"
        fi
    fi
}

# Main function
main() {
    install_bootstrap

    # Check if the first argument is a flag
    if [ "${1#-}" != "$1" ]; then
        set -- unbound "$@"
    fi

    # Execute the command
    log "Starting Unbound..."
    exec "$@"
}

# Run main function with all script arguments
main "$@"
