#!/usr/bin/env python3
"""Build separately, then verify the documented direct-API example with Docker."""

import base64
import json
from pathlib import Path
import socket
import subprocess
import sys
import time
import urllib.error
import urllib.request


KEA_DIR = Path(__file__).resolve().parents[1]


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True).strip()


def check_api(port, command, authenticated=True):
    headers = {"Content-Type": "application/json"}
    if authenticated:
        credentials = base64.b64encode(b"kea-api-test:local-test-only").decode()
        headers["Authorization"] = f"Basic {credentials}"
    request = urllib.request.Request(
        f"http://127.0.0.1:{port}/",
        data=json.dumps({"command": command}).encode(),
        headers=headers,
    )
    # These requests must stay on the local host, even when a proxy is configured.
    opener = urllib.request.build_opener(urllib.request.ProxyHandler({}))
    with opener.open(request, timeout=2) as response:
        assert response.status == 200
        payload = json.load(response)
    assert isinstance(payload, list) and len(payload) == 1, payload
    assert payload[0]["result"] == 0, payload
    if command == "version-get":
        assert KEA_DIR.joinpath("VERSION").read_text().strip() in payload[0]["text"], payload


def wait_for_apis(container):
    deadline = time.monotonic() + 30
    while True:
        try:
            for port in (8004, 8006):
                for command in ("version-get", "status-get"):
                    check_api(port, command)
            for port in (8004, 8006):
                try:
                    check_api(port, "version-get", authenticated=False)
                except urllib.error.HTTPError as error:
                    assert error.code == 401, error
                else:
                    raise AssertionError(f"Port {port} accepted an unauthenticated request")
            return
        except urllib.error.HTTPError:
            raise
        except (urllib.error.URLError, TimeoutError, ConnectionError):
            if time.monotonic() >= deadline:
                raise
            assert docker("inspect", "--format", "{{.State.Running}}", container) == "true"
            time.sleep(0.25)


def main():
    image = sys.argv[1] if len(sys.argv) == 2 else "kea:direct-api-test"
    config = KEA_DIR / "examples" / "direct-api"
    for filename in ("keactrl.conf", "kea-dhcp4.conf", "kea-dhcp6.conf", "api-credentials"):
        assert (config / filename).is_file(), f"Missing runnable example: {filename}"
    for port in (8004, 8006):
        with socket.socket() as probe:
            probe.bind(("127.0.0.1", port))
    mount = f"type=bind,src={config},dst=/etc/kea,readonly"
    for daemon in ("kea-dhcp4", "kea-dhcp6"):
        version = docker("run", "--rm", "--network", "none", "--entrypoint", daemon, image, "-v")
        assert version == KEA_DIR.joinpath("VERSION").read_text().strip(), version
        docker("run", "--rm", "--network", "none", "--mount", mount,
               "--entrypoint", daemon, image, "-t", f"/etc/kea/{daemon}.conf")
        dependencies = docker("run", "--rm", "--network", "none", "--entrypoint", "ldd",
                              image, f"/usr/local/sbin/{daemon}")
        assert "not found" not in dependencies, dependencies
    container = docker("run", "-d", "--network", "host", "--mount", mount, image)
    try:
        wait_for_apis(container)
        print("PASS: DHCPv4 and DHCPv6 version-get/status-get")
        docker("restart", "--timeout", "5", container)
        wait_for_apis(container)
        print("PASS: both APIs respond after container restart")
    except BaseException:
        print(docker("logs", container), file=sys.stderr)
        raise
    finally:
        docker("rm", "-f", container)


if __name__ == "__main__":
    main()
