#!/usr/bin/env bash

# Exit on error, print commands for debugging
set -ex

# Configure default paths
ROOTKEY=${ROOTKEY:-"/var/cache/knot-resolver/root.keys"}
CACHE=${CACHE:-"/var/cache/knot-resolver"}

# The trust anchor is persistent state: only remove it when explicitly
# requested, otherwise a normal restart would discard cached DNSSEC trust.
if [ "${RESET_TRUST_ANCHOR:-0}" = "1" ] && [ -e "$ROOTKEY" ]; then
    rm -f -- "$ROOTKEY"
fi

# Create cache directory if it doesn't exist
mkdir -p "$CACHE"

# Handle different command formats
if [ "${1#-}" != "$1" ]; then
    # Copy the mounted config into a writable run dir and replace only the
    # rundir value, avoiding a duplicate scalar key from a second -c file.
    RUNTIME_CFG="/run/knot-resolver/config.yaml"
    SRC_CFG=""
    prev=""
    for arg in "$@"; do
        if [ "${prev}" = "-c" ] || [ "${prev}" = "--config" ]; then SRC_CFG="${arg}"; break; fi
        prev="${arg}"
    done
    [ -n "${SRC_CFG}" ] || SRC_CFG="/etc/knot-resolver/config.yaml"
    cp "${SRC_CFG}" "${RUNTIME_CFG}"
    mkdir -p "/run/knot-resolver/cache"
    if grep -q "^[[:space:]]*rundir:" "${RUNTIME_CFG}"; then
        sed -i 's|^[[:space:]]*rundir:.*|rundir: "/run/knot-resolver"|' "${RUNTIME_CFG}"
    else
        printf 'rundir: "/run/knot-resolver"\n' >> "${RUNTIME_CFG}"
    fi
    if grep -q "^[[:space:]]*storage:" "${RUNTIME_CFG}"; then
        sed -i 's|^[[:space:]]*storage:.*|  storage: "/run/knot-resolver/cache"|' "${RUNTIME_CFG}"
    elif grep -q "^cache:" "${RUNTIME_CFG}"; then
        sed -i '/^cache:/a\  storage: "/run/knot-resolver/cache"' "${RUNTIME_CFG}"
    else
        printf 'cache:\n  storage: "/run/knot-resolver/cache"\n' >> "${RUNTIME_CFG}"
    fi
    args=()
    prev=""
    replaced=0
    for arg in "$@"; do
        if { [ "${prev}" = "-c" ] || [ "${prev}" = "--config" ]; } && [ "${arg}" = "${SRC_CFG}" ]; then
            args+=("${RUNTIME_CFG}")
            replaced=1
        else
            args+=("${arg}")
        fi
        prev="${arg}"
    done
    if [ "${replaced}" -eq 0 ]; then
        args=(-c "${RUNTIME_CFG}" "${args[@]}")
    fi
    set -- "${args[@]}"
    exec /usr/bin/knot-resolver "$@"
else
    # Otherwise, execute the command directly
    exec "$@"
fi
