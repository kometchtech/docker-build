#!/usr/bin/env sh
# Entrypoint script for Knot DNS container

set -e

# Directories are created and chowned to knot at build time; these checks only
# cover cases where a directory was replaced by a mount.
for dir in /etc/knot /run/knot /var/lib/knot; do
  if [ ! -d "$dir" ]; then
    echo "Creating directory: $dir"
    mkdir -p "$dir"
  fi
done

# Clean up any stale socket or pid files
if [ -d /run/knot ]; then
  if [ -f /run/knot/knot.pid ] || [ -f /run/knot/knot.sock ]; then
    rm -f /run/knot/knot.*
  fi
fi

# Initialize configuration database if it doesn't exist
if [ ! -d /var/lib/knot/confdb ]; then
  echo "Initializing configuration database..."
  /usr/local/sbin/knotc -C /var/lib/knot/confdb conf-init
fi

# Ensure we have a proper configuration
if [ ! -f /etc/knot/knot.conf ] && [ -f /etc/knot-dns/knot.sample.conf ]; then
  echo "No configuration found, copying sample config..."
  # Copy the sample config to the standard location. The sample keeps
  # 'user: knot:knot' and the upstream loopback-only listen default; to listen
  # on other interfaces, mount a custom /etc/knot/knot.conf or pass explicit
  # knotd arguments. This script intentionally rewrites neither setting.
  cp /etc/knot-dns/knot.sample.conf /etc/knot/knot.conf

  # Change log target to stdout
  sed -i 's|  - target: syslog|  - target: stdout|g' /etc/knot/knot.conf

  echo "Sample configuration prepared at /etc/knot/knot.conf"
fi

if [ -f /etc/knot/knot.conf ]; then
  echo "Checking configuration..."
  /usr/local/sbin/knotc -c /etc/knot/knot.conf conf-check
  echo "Starting Knot DNS with configuration..."
  # exec keeps knotd as the supervised child: tini's signals reach it and an
  # exited knotd stops the container.
  exec /usr/local/sbin/knotd -c /etc/knot/knot.conf -v "$@"
else
  echo "ERROR: No valid configuration found" >&2
  exit 1
fi
