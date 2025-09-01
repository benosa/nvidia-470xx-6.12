#!/usr/bin/env bash
set -euo pipefail

die() { echo "[ERR] $*" >&2; exit 1; }
step() { echo "[..] $*" >&2; }

if ! command -v systemctl >/dev/null 2>&1; then
  die "systemd/systemctl not found; cannot control graphical target"
fi

# Stop graphical session and display managers
step "Switching to multi-user (text) target"
sudo systemctl set-default multi-user.target >/dev/null 2>&1 || true
sudo systemctl isolate multi-user.target || true

# Try stopping common DMs explicitly (idempotent)
for dm in gdm gdm3 sddm lightdm lxdm lxdm.service display-manager; do
  if systemctl is-active --quiet "$dm"; then
    step "Stopping $dm"
    sudo systemctl stop "$dm" || true
    sudo systemctl disable "$dm" || true
  fi
done

# Unload NVIDIA modules if present
step "Unloading NVIDIA kernel modules"
for mod in nvidia_drm nvidia_modeset nvidia_uvm nvidia_peermem nvidia; do
  if lsmod | grep -q "^${mod}\b"; then
    sudo modprobe -r "$mod" || true
  fi
done

# Remove DKMS builds if present
if command -v dkms >/dev/null 2>&1; then
  step "Removing DKMS modules for nvidia if present"
  # Attempt to remove known variants (ignore failures)
  for namever in "nvidia/470.256.02" "nvidia-470/470.256.02" "nvidia/470"; do
    sudo dkms remove -m "${namever%%/*}" -v "${namever##*/}" --all >/dev/null 2>&1 || true
  done
fi

# Remove installed module files from current kernel (guarded)
KVER=$(uname -r)
MODDIR="/lib/modules/${KVER}"
if [ -d "$MODDIR" ]; then
  step "Cleaning module files under $MODDIR (updates/dkms)"
  sudo find "$MODDIR" -type f \( -name 'nvidia*.ko' -o -name 'nvidia*.ko.xz' -o -name 'nvidia*.ko.zst' \) \
    -path "*/updates/*" -print -delete || true
  sudo depmod -a "$KVER" || true
fi

step "Done. You are now in text mode with NVIDIA modules removed (as much as possible)."

