#!/usr/bin/env sh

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
    # If first argument starts with a hyphen, pass it to the resolver CLI,
    # which reads the YAML config and supervises kresd.
    exec /usr/bin/knot-resolver "$@"
else
    # Otherwise, execute the command directly
    exec "$@"
fi
