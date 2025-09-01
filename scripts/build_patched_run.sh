#!/usr/bin/env bash
set -euo pipefail

die() { echo "[ERR] $*" >&2; exit 1; }
step() { echo "[..] $*" >&2; }

VER="470.256.02"
OUT="NVIDIA-Linux-x86_64-${VER}-patched.run"

UNPACK_DIR="work/unpack"
MAKESELF="${UNPACK_DIR}/makeself.sh"
START="./nvidia-installer"
DEFAULT_ARGS=("--dkms" "--no-cc-version-check")

[ -d "$UNPACK_DIR" ] || die "Directory $UNPACK_DIR not found (extract the original .run first)"
[ -x "$MAKESELF" ] || die "makeself.sh not found/executable at $MAKESELF"
[ -x "${UNPACK_DIR}/nvidia-installer" ] || die "nvidia-installer not found in $UNPACK_DIR"

step "Building self-extracting run: $OUT"
(
  cd "$UNPACK_DIR"
  bash ./makeself.sh --nocomp \
    --target-os Linux \
    --target-arch x86_64 \
    . "../${OUT}" \
    "NVIDIA Linux graphics driver ${VER} (patched for 6.12)" \
    "$START" "${DEFAULT_ARGS[@]}"
)

step "Created: ${OUT}"
