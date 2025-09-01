# NVIDIA 470.256.02 on Linux 6.12 — Patched Installer and DKMS Setup

This repo provides scripts and a patch to install the legacy NVIDIA 470.256.02 driver on Linux kernel 6.12 with DKMS support. It does not include NVIDIA binaries in git. You can either build a patched self-extracting `.run` locally or install directly from unpacked sources.

## What’s Included
- Patch for Linux 6.12 compatibility (DRM/ACPI adjustments).
- Helper scripts to prepare boot (KMS + blacklist nouveau), stop/start graphics, build DKMS modules, and package a patched `.run`.
- Local installer script that extracts the original NVIDIA `.run`, applies patches, and installs with DKMS.

## Supported GPUs
470.xx typically supports Kepler-based GPUs (e.g., GeForce 600/700 series, many Quadro K-series). Exact support is listed in the driver under `supported-gpus/supported-gpus.json` once unpacked.

## Prerequisites
- Root/sudo access.
- Installed build tools and kernel headers for your running kernel, e.g. on Debian/Ubuntu:
  - `sudo apt install build-essential dkms linux-headers-$(uname -r)`
- If Secure Boot is enabled, either enroll a MOK for DKMS or temporarily disable Secure Boot.

## Quick Start (recommended)
1) Copy the original driver file to repo root:
   - `NVIDIA-Linux-x86_64-470.256.02.run`

2) Prepare boot (KMS + blacklist nouveau):
- `sudo bash scripts/prepare_nvidia_boot.sh`

3) Switch to text mode and remove old NVIDIA:
- `bash scripts/disable_graphics_and_purge_nvidia.sh`

4) Build a patched self-extracting installer:
- `bash scripts/build_patched_run.sh`
  - Output: `work/NVIDIA-Linux-x86_64-470.256.02-patched.run`
  - The runfile is tagged `TARGET_OS=Linux` and `TARGET_ARCH=x86_64` and defaults to `--dkms --no-cc-version-check`.

5) Install via patched `.run` (DKMS):
- `sudo bash work/NVIDIA-Linux-x86_64-470.256.02-patched.run`

6) Re-enable graphics:
- `bash scripts/enable_graphics.sh`

7) Verify:
- `lsmod | grep -E '^nvidia'`
- `dmesg | grep -i nvidia | tail -n 50`
- `nvidia-smi`

## Alternative: Install from unpacked kernel sources
If you prefer to avoid running the self-extractor:

- Extract and patch only (no system changes):
  - `sh NVIDIA-Linux-x86_64-470.256.02.run --extract-only --target work/unpack`
  - `patch -Np1 -d work/unpack/kernel < nvidia-470xx-fix-linux-6.12.patch`

- Install DKMS from unpacked sources:
  - `bash scripts/install_from_unpack_kernel.sh --dkms`

- One-off install for current kernel (non-DKMS):
  - `IGNORE_CC_MISMATCH=1 make -C work/unpack/kernel -j$(nproc) modules`
  - `bash scripts/install_from_unpack_kernel.sh`
  - Load modules in order: `modprobe nvidia; modprobe nvidia-uvm; modprobe nvidia-modeset; modprobe nvidia-drm modeset=1`

## Notes & Nuances
- Kernel param: ensure `nvidia-drm.modeset=1` is present in GRUB for proper KMS.
- Blacklist nouveau: the scripts set up `/etc/modprobe.d/blacklist-nouveau.conf` and regenerate initramfs.
- GCC mismatch: the installer and DKMS are configured to ignore compiler version mismatch; ideally match your kernel’s GCC, but this avoids spurious failures.
- ACPI message on some laptops: a benign ACPI BIOS error (AE_AML_BUFFER_LIMIT) may appear when the firmware’s `_ROM` method is broken. It doesn’t impact functionality; BIOS update may help.
- Secure Boot: DKMS modules must be signed or Secure Boot disabled; the system may prompt for MOK enrollment.

## Cleaning
- Remove temporary workspace: `rm -rf work`
- Uninstall driver: `sudo nvidia-installer --uninstall || true`
- Re-enable graphics: `bash scripts/enable_graphics.sh`

## Release Publishing (GitHub)
- Tag: `git tag v470.256.02-linux-6.12 && git push origin v470.256.02-linux-6.12`
- Build run: `bash scripts/build_patched_run.sh`
- Checksums: `sha256sum work/NVIDIA-Linux-x86_64-470.256.02-patched.run > SHA256SUMS`
- Release (with GitHub CLI):
  - `gh release create v470.256.02-linux-6.12 -t "NVIDIA 470.256.02 for Linux 6.12" -n "Patched driver + DKMS scripts"`
  - `gh release upload v470.256.02-linux-6.12 work/NVIDIA-Linux-x86_64-470.256.02-patched.run SHA256SUMS`

> NVIDIA binaries are proprietary. This repo keeps only scripts/patches; publish `.run` only if license terms allow.

