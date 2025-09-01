#!/usr/bin/env bash
set -euo pipefail

VER="470.256.02"
RUNFILE="NVIDIA-Linux-x86_64-${VER}.run"
BASE_PATCH="nvidia-470xx-fix-linux-6.12.patch"   # это ты скачал по ссылке
WORKDIR="$PWD/work"
REPO_ROOT="$PWD"

die(){ echo "ERROR: $*"; exit 1; }
step(){ printf "\n\033[1;36m==> %s\033[0m\n" "$*"; }

DRY_RUN=0
if [[ "${1:-}" == "--dry-run" ]]; then
  DRY_RUN=1
fi

# 0) Проверки
[[ -f "$RUNFILE" ]]   || die "не найден $RUNFILE в $PWD"
[[ -f "$BASE_PATCH" ]]|| die "не найден $BASE_PATCH в $PWD (скачай из гиста и положи рядом)"

# 1) Рабочая папка
step "Готовим рабочую папку"
mkdir -p "$WORKDIR"
rm -rf "$WORKDIR/unpack"
sh "$RUNFILE" --extract-only --target "$WORKDIR/unpack"

# Определяем каталог драйвера с 'kernel/'
DRVDIR=""
if [[ -d "$WORKDIR/unpack/NVIDIA-Linux-x86_64-${VER}/kernel" ]]; then
  DRVDIR="$WORKDIR/unpack/NVIDIA-Linux-x86_64-${VER}"
elif [[ -d "$WORKDIR/unpack/kernel" ]]; then
  DRVDIR="$WORKDIR/unpack"
else
  # пробуем autodetect один вариант
  mapfile -t _cands < <(find "$WORKDIR/unpack" -maxdepth 2 -type d -name kernel | sed 's#/kernel$##')
  if [[ ${#_cands[@]} -eq 1 ]]; then
    DRVDIR="${_cands[0]}"
  fi
fi
[[ -n "$DRVDIR" && -d "$DRVDIR/kernel" ]] || die "каталог драйвера с kernel/ не найден в $WORKDIR/unpack"
cd "$DRVDIR"

# 2) Применяем базовый патч из гиста (обязателен)
step "Патчим ядро драйвера (базовый 6.12)"
patch -Np1 -d kernel < "$REPO_ROOT/$BASE_PATCH"

# 3) Генерируем и применяем extra-патч (ACPI + DRM)
step "Создаём extra-патч (ACPI/DRM) и применяем"
EXTRA_PATCH="$WORKDIR/nvidia-470xx-linux-6.12-extra.patch"
cat > "$EXTRA_PATCH" <<'PATCH'
--- a/nvidia/nv-acpi.c
+++ b/nvidia/nv-acpi.c
@@ -688,7 +688,15 @@ void NV_API_CALL nv_acpi_methods_init(NvU32 *handlesPresent)
             if (!nvif_parent_gpu_handle) /* unknown error */
                 break;

-            retVal = acpi_bus_get_device(nvif_parent_gpu_handle, &device);
+            #if LINUX_VERSION_CODE < KERNEL_VERSION(6,12,0)
+            retVal = acpi_bus_get_device(nvif_parent_gpu_handle, &device);
+            #else
+            /* acpi_bus_get_device() removed in 6.12; use acpi_fetch_acpi_dev() */
+            device = acpi_fetch_acpi_dev(nvif_parent_gpu_handle);
+            if (device)
+                retVal = 0;
+            else
+                retVal = -ENODEV;

             if (ACPI_FAILURE(retVal) || !device)
                 break;
PATCH
patch -Np1 -d kernel < "$EXTRA_PATCH"

if [[ $DRY_RUN -eq 1 ]]; then
  step "DRY-RUN: пропускаем изменения системы и установку"
  echo "Извлечено в: $DRVDIR"
  if [[ -x "$DRVDIR/nvidia-installer" ]]; then
    echo "Найден инсталлятор: $DRVDIR/nvidia-installer"
  else
    echo "Предупреждение: nvidia-installer не найден в $DRVDIR"
  fi
  exit 0
fi

# 4) Отключаем nouveau (идемпотентно) и обновляем initramfs
step "Отключаем nouveau"
sudo mkdir -p /etc/modprobe.d
if ! grep -qs '^blacklist nouveau' /etc/modprobe.d/blacklist-nouveau.conf 2>/dev/null; then
  echo -e "blacklist nouveau\noptions nouveau modeset=0" | sudo tee /etc/modprobe.d/blacklist-nouveau.conf >/dev/null
fi
command -v update-initramfs >/dev/null && sudo update-initramfs -u || true
command -v dracut >/dev/null && sudo dracut -f || true

# 5) Установка через инсталлятор NVIDIA с DKMS
step "Останавливаем display manager"
sudo systemctl stop gdm 2>/dev/null || true
sudo systemctl stop sddm 2>/dev/null || true
sudo systemctl stop lightdm 2>/dev/null || true

step "Устанавливаем NVIDIA ${VER} (DKMS, no-cc-version-check)"
sudo ./nvidia-installer --dkms --no-cc-version-check --no-x-check --no-opengl-files

# 6) Включаем KMS и обновляем GRUB
step "Включаем KMS и правим GRUB"
if [[ -f /etc/default/grub ]]; then
  sudo sed -i 's/GRUB_CMDLINE_LINUX_DEFAULT="/&nvidia-drm.modeset=1 rdblacklist=nouveau nouveau.modeset=0 /' /etc/default/grub
  command -v update-grub >/dev/null && sudo update-grub || \
  command -v grub2-mkconfig >/dev/null && sudo grub2-mkconfig -o /boot/grub2/grub.cfg || true
fi

step "Перезагрузка"
sudo systemctl set-default graphical.target || true
sudo reboot
