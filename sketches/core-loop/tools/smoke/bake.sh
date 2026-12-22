#!/usr/bin/env bash
# Builds and runs the smoke simulation (needs nvcc and a CUDA card).
#   bash sketches/core-loop/tools/smoke/bake.sh [out-dir]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$here/../../assets/smoke}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
nvcc=$(command -v nvcc || echo /opt/cuda/bin/nvcc)
"$nvcc" -O3 --use_fast_math -o "$work/column" "$here/column.cu" -lz
mkdir -p "$out"
nice -n 10 "$work/column" "$out" column
