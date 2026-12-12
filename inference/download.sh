#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
for name in Inkling-2-Mini-Base Inkling-2-Mini; do
  .venv/bin/hf download "thinkingmachines/$name" --exclude mtp.safetensors
done
