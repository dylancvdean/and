#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ "$(uname -s)" = Darwin ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ]; then
    if [ ! -x .venv/bin/python ]; then
        echo "Install the MLX runtime first with ./setup.sh." >&2
        exit 1
    fi
    exec .venv/bin/python inference/launcher.py "$@"
fi
exec python3 inference/launcher.py "$@"
