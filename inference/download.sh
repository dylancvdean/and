#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
exec .venv/bin/python inference/serve.py --download "$@"
