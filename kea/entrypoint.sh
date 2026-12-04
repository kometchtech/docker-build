#!/bin/bash
# Entrypoint for the Kea image.
#
# Start the enabled daemons as children of this shell so tini can forward
# signals to them and a crashed daemon stops the container.

set -e -u

RUNPATH="/usr/local/var/run/kea"
KEACTRL_CONF="/etc/kea/keactrl.conf"

# Send daemon logs to stdout; keactrl only sets this variable when unset.
: "${KEA_LOGGER_DESTINATION:=/dev/stdout}"
export KEA_LOGGER_DESTINATION

if [ ! -f "${KEACTRL_CONF}" ]; then
    echo "Missing ${KEACTRL_CONF}" >&2
    exit 1
fi

mkdir -p "${RUNPATH}"
# The directory is pre-created and owned by kea at build time; do not
# attempt a chmod here (it fails when the path is a root-owned mount).

# Remove stale PID files from an earlier run. The run directory is created
# and chowned to kea at build time, so no root-only chown is needed here.
for pid_file in "${RUNPATH}"/*.pid; do
    [ -e "${pid_file}" ] || continue
    if [ "$(id -u)" -eq 0 ] || [ -O "${pid_file}" ]; then
        rm -f -- "${pid_file}"
    fi
done

# keactrl.conf is a shell file. Reuse its service paths, flags and enable
# switches, but start the daemons directly to keep their PIDs as our children.
# shellcheck source=/dev/null
. "${KEACTRL_CONF}"

pids=()

start_daemon() {
    name="$1"
    enabled="$2"
    binary="$3"
    config="$4"
    options="${5-}"

    [ "${enabled}" = "yes" ] || return 0
    [ -x "${binary}" ] || { echo "Kea binary not found: ${binary}" >&2; exit 1; }

    # The daemon is backgrounded below and supervised by this script; do not
    # force Kea's -d flag, which sets maximum debug verbosity.
    echo "Starting ${name}: ${binary} -c ${config} ${options}"
    # shellcheck disable=SC2086 # options is a list of CLI flags
    "${binary}" -c "${config}" ${options} &
    pids+=("$!")
}

start_daemon dhcp4 "${dhcp4:-no}" "${dhcp4_srv:-/usr/local/sbin/kea-dhcp4}" \
    "${kea_dhcp4_config_file:-/etc/kea/kea-dhcp4.conf}" "${dhcp4_cli_options:-}"
start_daemon dhcp6 "${dhcp6:-no}" "${dhcp6_srv:-/usr/local/sbin/kea-dhcp6}" \
    "${kea_dhcp6_config_file:-/etc/kea/kea-dhcp6.conf}" "${dhcp6_cli_options:-}"
start_daemon dhcp-ddns "${dhcp_ddns:-no}" "${dhcp_ddns_srv:-/usr/local/sbin/kea-dhcp-ddns}" \
    "${kea_dhcp_ddns_config_file:-/etc/kea/kea-dhcp-ddns.conf}" "${dhcp_ddns_cli_options:-}"

if [ "${#pids[@]}" -eq 0 ]; then
    echo "No Kea services enabled in ${KEACTRL_CONF}" >&2
    exit 1
fi

terminate() {
    trap - TERM INT
    for pid in "${pids[@]}"; do
        kill -TERM "${pid}" 2>/dev/null || true
    done
    for pid in "${pids[@]}"; do
        wait "${pid}" 2>/dev/null || true
    done
}

trap 'terminate; exit 143' TERM INT

status=0
# wait -n returns as soon as any supervised daemon exits, including a crash.
wait -n "${pids[@]}" || status=$?
terminate
exit "${status}"
