#!/usr/bin/env sh

set -e

# The container runs as _dnsdist already, so no -u/-g privilege drop is needed.
# If explicitly started as root, fix up ownership only in that case so this
# entrypoint also works when run as the unprivileged user.
if [ "$(id -u)" -eq 0 ]; then
    chown _dnsdist:_dnsdist /etc/dnsdist /var/log/dnsdist 2>/dev/null || true
fi

# デフォルトのコマンドとパラメータ
DEFAULT_CMD="dnsdist --supervised --disable-syslog --log-timestamps --config /etc/dnsdist/dnsdist.yaml"

# 引数が渡されていれば使用し、なければデフォルトを使用
if [ $# -eq 0 ]; then
    # 引数がない場合はデフォルトコマンドを使用
    exec $DEFAULT_CMD
else
    # 引数がある場合はそれを使用
    exec "$@"
fi
