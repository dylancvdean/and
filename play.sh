#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ "$(uname -s)" = Darwin ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ] && [ -x .venv/bin/python ]; then
    exec .venv/bin/python inference/launcher.py "$@"
fi
exec python3 inference/launcher.py "$@"
