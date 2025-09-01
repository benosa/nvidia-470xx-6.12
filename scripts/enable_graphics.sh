#!/usr/bin/env bash
set -euo pipefail

die() { echo "[ERR] $*" >&2; exit 1; }
step() { echo "[..] $*" >&2; }

if ! command -v systemctl >/dev/null 2>&1; then
  die "systemd/systemctl not found; cannot control graphical target"
fi

# Re-enable a display manager if present
for dm in gdm gdm3 sddm lightdm lxdm display-manager; do
  if systemctl list-unit-files | grep -q "^${dm}\.service"; then
    step "Enabling and starting $dm"
    sudo systemctl enable "$dm" || true
    sudo systemctl start "$dm" || true
    found=1
    break
  fi
done

# Fallback: switch to graphical target
if ! systemctl is-active --quiet graphical.target; then
  step "Switching to graphical target"
  sudo systemctl set-default graphical.target >/dev/null 2>&1 || true
  sudo systemctl isolate graphical.target || true
fi

step "Graphical session should be up."

