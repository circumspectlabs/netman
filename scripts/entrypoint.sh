#!/bin/sh
set -e

case "$1" in
  sh)
    exec sh
    ;;
  bash)
    exec bash
    ;;
  zsh)
    exec zsh
    ;;
esac

if [ -d "${ENTRYPOINTD}" ]; then
  find "${ENTRYPOINTD}" -type f -executable -print0 | LC_ALL=C sort -z | xargs -0 -t -I {} "{}"
fi

exec /usr/bin/supervisord -c /etc/supervisor/supervisord.conf --nodaemon
