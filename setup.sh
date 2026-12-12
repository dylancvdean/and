#!/bin/sh
set -eu
cd "$(dirname "$0")"
if [ ! -x .venv/bin/python ]; then
    uv venv --python 3.13
fi
uv pip install --python .venv/bin/python -r inference/requirements.txt
exec ./inference/download.sh
