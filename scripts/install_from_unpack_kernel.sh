#!/usr/bin/env bash
set -euo pipefail

die(){ echo "[ERR] $*" >&2; exit 1; }
step(){ echo "[..] $*" >&2; }

VER="470.256.02"
UNPACK_KERNEL_DIR="work/unpack/kernel"

usage(){
  cat >&2 <<EOF
Usage: $0 [--dkms]

Install NVIDIA ${VER} kernel modules from ${UNPACK_KERNEL_DIR}:

  --dkms   Install via DKMS (persists across kernel updates).
           If DKMS is unavailable or fails, you can run without this
           flag to install modules only for the current kernel.

Prereqs: linux-headers for current kernel, build tools, root rights.
EOF
}

DKMS=0
if [[ "${1:-}" == "--dkms" ]]; then
  DKMS=1
elif [[ -n "${1:-}" ]]; then
  usage; exit 1
fi

[[ -d "$UNPACK_KERNEL_DIR" ]] || die "Not found: $UNPACK_KERNEL_DIR (extract the .run first)"

KVER=$(uname -r)
MODDIR="/lib/modules/${KVER}/kernel/drivers/video"

if [[ $DKMS -eq 1 ]]; then
  command -v dkms >/dev/null 2>&1 || die "dkms not found (install dkms or run without --dkms)"
SRCDIR="/usr/src/nvidia-470-${VER}"

  step "Preparing DKMS source at $SRCDIR"
  sudo rm -rf "$SRCDIR"
  sudo mkdir -p "$SRCDIR"
  sudo rsync -a --delete "$UNPACK_KERNEL_DIR/" "$SRCDIR/"

  step "Writing dkms.conf"
  sudo tee "$SRCDIR/dkms.conf" >/dev/null <<'DKMS'
PACKAGE_NAME="nvidia-470"
PACKAGE_VERSION="470.256.02"
AUTOINSTALL="yes"

# Build all kernel interface modules via NVIDIA's Makefile
MAKE[0]="'make' -j$(nproc) KERNEL_UNAME=${kernelver} IGNORE_CC_MISMATCH=1 modules"
CLEAN="'make' clean"

# All modules are built in the source dir
BUILT_MODULE_LOCATION[0]="."
BUILT_MODULE_NAME[0]="nvidia"
DEST_MODULE_LOCATION[0]="/kernel/drivers/video"

BUILT_MODULE_LOCATION[1]="."
BUILT_MODULE_NAME[1]="nvidia-uvm"
DEST_MODULE_LOCATION[1]="/kernel/drivers/video"

BUILT_MODULE_LOCATION[2]="."
BUILT_MODULE_NAME[2]="nvidia-modeset"
DEST_MODULE_LOCATION[2]="/kernel/drivers/video"

BUILT_MODULE_LOCATION[3]="."
BUILT_MODULE_NAME[3]="nvidia-drm"
DEST_MODULE_LOCATION[3]="/kernel/drivers/video"

BUILT_MODULE_LOCATION[4]="."
BUILT_MODULE_NAME[4]="nvidia-peermem"
DEST_MODULE_LOCATION[4]="/kernel/drivers/video"
DKMS

  step "dkms add/build/install nvidia-470/${VER}"
  sudo dkms remove -m nvidia-470 -v "$VER" --all >/dev/null 2>&1 || true
  sudo dkms add -m nvidia-470 -v "$VER"
  sudo dkms build -m nvidia-470 -v "$VER"
  sudo dkms install -m nvidia-470 -v "$VER" --force

  step "Done via DKMS. You may load modules: nvidia, nvidia-uvm, nvidia-modeset, nvidia-drm"
  exit 0
fi

# Non-DKMS path: install built .ko for current kernel
for f in nvidia.ko nvidia-uvm.ko nvidia-modeset.ko nvidia-drm.ko; do
  [[ -f "$UNPACK_KERNEL_DIR/$f" ]] || die "Missing $UNPACK_KERNEL_DIR/$f (build failed?)"
done

step "Installing modules to $MODDIR for kernel $KVER"
sudo mkdir -p "$MODDIR"
sudo install -m644 "$UNPACK_KERNEL_DIR"/nvidia*.ko "$MODDIR/"
sudo depmod -a "$KVER"

step "Installed. Load order example: modprobe nvidia; modprobe nvidia-uvm; modprobe nvidia-modeset; modprobe nvidia-drm modeset=1"
echo "[OK] Modules installed for current kernel: $KVER"
