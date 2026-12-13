#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ "$(uname -s)" = Darwin ] && [ "$(sysctl -n hw.optional.arm64 2>/dev/null || true)" = 1 ]; then
    if [ ! -x .venv/bin/python ]; then
        uv venv --python 3.13
    fi
    uv pip install --python .venv/bin/python -r inference/requirements.txt
fi
exec ./play.sh "$@"
