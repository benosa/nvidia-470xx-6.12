#!/usr/bin/env bash
set -euo pipefail

# Prepare system for NVIDIA 470 on modern kernels:
# - Add kernel param: nvidia-drm.modeset=1
# - Blacklist nouveau (and disable its modeset)
# - Regenerate initramfs
# - Update GRUB config

die() { echo "[ERR] $*" >&2; exit 1; }
step() { echo "[..] $*" >&2; }

require_root() {
  if [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    if command -v sudo >/dev/null 2>&1; then
      exec sudo -- "$0" "$@"
    else
      die "Run as root or install sudo"
    fi
  fi
}

ensure_cmdline_param() {
  local file="/etc/default/grub"
  local param="nvidia-drm.modeset=1"
  [[ -f "$file" ]] || die "$file not found"

  # Backup once
  if [[ ! -f "/etc/default/grub.nvidia.bak" ]]; then
    cp -a "$file" "/etc/default/grub.nvidia.bak"
  fi

  if grep -qE '^GRUB_CMDLINE_LINUX_DEFAULT=' "$file"; then
    if ! grep -q "$param" "$file"; then
      step "Injecting $param into GRUB_CMDLINE_LINUX_DEFAULT"
      sed -i -E "s/^(GRUB_CMDLINE_LINUX_DEFAULT=\")([^\"]*)(\")/\1\2 ${param}\3/" "$file"
    fi
  elif grep -qE '^GRUB_CMDLINE_LINUX=' "$file"; then
    if ! grep -q "$param" "$file"; then
      step "Injecting $param into GRUB_CMDLINE_LINUX"
      sed -i -E "s/^(GRUB_CMDLINE_LINUX=\")([^\"]*)(\")/\1\2 ${param}\3/" "$file"
    fi
  else
    step "Adding GRUB_CMDLINE_LINUX_DEFAULT with $param"
    printf '\nGRUB_CMDLINE_LINUX_DEFAULT="%s"\n' "$param" >> "$file"
  fi
}

ensure_blacklist_nouveau() {
  local conf="/etc/modprobe.d/blacklist-nouveau.conf"
  local need_write=0
  if [[ ! -f "$conf" ]]; then
    need_write=1
  else
    grep -q '^blacklist nouveau' "$conf" || need_write=1
    grep -q '^options nouveau modeset=0' "$conf" || need_write=1
  fi

  if [[ $need_write -eq 1 ]]; then
    step "Blacklisting nouveau in $conf"
    cat > "$conf" <<'EOF'
blacklist nouveau
options nouveau modeset=0
EOF
  fi
}

rebuild_initramfs() {
  if command -v update-initramfs >/dev/null 2>&1; then
    step "Running update-initramfs -u"
    update-initramfs -u
  elif command -v dracut >/dev/null 2>&1; then
    step "Running dracut -f"
    dracut -f
  elif command -v mkinitcpio >/dev/null 2>&1; then
    step "Running mkinitcpio -P"
    mkinitcpio -P
  else
    step "No initramfs tool found (update-initramfs/dracut/mkinitcpio); skip"
  fi
}

update_grub_cfg() {
  if command -v update-grub >/dev/null 2>&1; then
    step "Running update-grub"
    update-grub
    return
  fi
  local cfg="/boot/grub/grub.cfg"
  local cfg2="/boot/grub2/grub.cfg"
  if command -v grub-mkconfig >/dev/null 2>&1; then
    if [[ -f "$cfg" ]]; then
      step "Running grub-mkconfig -o $cfg"
      grub-mkconfig -o "$cfg"
    elif [[ -f "$cfg2" ]]; then
      step "Running grub-mkconfig -o $cfg2"
      grub-mkconfig -o "$cfg2"
    else
      step "grub.cfg not found at $cfg or $cfg2; trying update-grub if present"
      command -v update-grub >/dev/null 2>&1 && update-grub || true
    fi
  elif command -v grub2-mkconfig >/dev/null 2>&1; then
    if [[ -f "$cfg2" ]]; then
      step "Running grub2-mkconfig -o $cfg2"
      grub2-mkconfig -o "$cfg2"
    else
      step "grub2-mkconfig found but $cfg2 missing"
    fi
  else
    step "No grub update tool found (update-grub/grub-mkconfig/grub2-mkconfig); skip"
  fi
}

main() {
  require_root "$@"
  step "Ensuring kernel param nvidia-drm.modeset=1"
  ensure_cmdline_param
  step "Ensuring nouveau is blacklisted"
  ensure_blacklist_nouveau
  step "Regenerating initramfs"
  rebuild_initramfs
  step "Updating GRUB configuration"
  update_grub_cfg
  echo "[OK] Boot setup updated. Reboot is recommended."
}

main "$@"

