#!/bin/sh
set -e

# Only root can change ownership. The image build pre-creates and chowns the
# runtime directories, so this is a no-op when running as pdns-recursor.
if [ "$(id -u)" = '0' ]; then
  if [ ! -d "/var/run/pdns-recursor" ]; then
    mkdir -p /var/run/pdns-recursor
  fi
  chown -R pdns-recursor:pdns-rec /var/lib/pdns-recursor /var/run/pdns-recursor /etc/powerdns
fi

# Handle command line arguments
if [ "${1#-}" != "$1" ]; then
  set -- pdns_recursor "$@"
fi

# Execute the process
exec "$@"
