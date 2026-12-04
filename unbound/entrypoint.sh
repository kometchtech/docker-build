#!/usr/bin/env bash

set -eo pipefail

ETC="/etc/unbound"
BOOTSTRAP="/usr/share/unbound/bootstrap"
CONTROL="/usr/share/unbound/control"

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

    # unbound-control keys/certs were generated at build time with
    # 'unbound-control-setup -d /usr/share/unbound/control'.
    for src in "${CONTROL}"/unbound_*.key "${CONTROL}"/unbound_*.pem; do
        [ -f "${src}" ] || continue
        dst="${ETC}/$(basename "${src}")"
        if [ ! -e "${dst}" ]; then
            if cp "${src}" "${dst}" 2>/dev/null; then
                chmod 0640 "${dst}" 2>/dev/null || :
                log "Installed $(basename "${src}") from image control data"
            else
                log "Warning: could not install $(basename "${src}"); /etc/unbound may be read-only"
            fi
        fi
    done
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
