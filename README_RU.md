# NVIDIA 470.256.02 под Linux 6.12 — патчи и DKMS

Этот проект содержит патч и скрипты для установки драйвера NVIDIA 470.256.02 на ядро Linux 6.12 с поддержкой DKMS. Бинарники NVIDIA в git не хранятся. Можно собрать пропатченный self-extract `.run` локально либо установить напрямую из распакованных исходников.

## Что входит
- Патч для совместимости с Linux 6.12 (правки DRM/ACPI).
- Скрипты для подготовки загрузки (KMS + blacklist nouveau), остановки/включения графики, сборки DKMS‑модулей, упаковки пропатченного `.run`.
- Локальный инсталлятор, который распаковывает оригинальный `.run`, применяет патчи и ставит через DKMS.

## Поддерживаемые GPU
Линейка 470.xx обычно поддерживает серию Kepler (GeForce 600/700, многие Quadro K‑серии). Точный список — в `supported-gpus/supported-gpus.json` после распаковки драйвера.

## Предварительные условия
- Права root/sudo.
- Инструменты сборки и заголовки ядра под текущую версию, например (Debian/Ubuntu):
  - `sudo apt install build-essential dkms linux-headers-$(uname -r)`
- Если включён Secure Boot — настройте MOK для DKMS или временно отключите Secure Boot.

## Быстрый старт (рекомендуется)
1) Положите оригинальный драйвер в корень репо:
   - `NVIDIA-Linux-x86_64-470.256.02.run`

2) Подготовьте загрузку (KMS + blacklist nouveau):
- `sudo bash scripts/prepare_nvidia_boot.sh`

3) Перейдите в текстовый режим и удалите старые NVIDIA:
- `bash scripts/disable_graphics_and_purge_nvidia.sh`

4) Соберите пропатченный self-extract `.run`:
- `bash scripts/build_patched_run.sh`
  - Результат: `work/NVIDIA-Linux-x86_64-470.256.02-patched.run`
  - Файл помечен `TARGET_OS=Linux`, `TARGET_ARCH=x86_64` и по умолчанию запускает `--dkms --no-cc-version-check`.

5) Установите через `.run` (DKMS):
- `sudo bash work/NVIDIA-Linux-x86_64-470.256.02-patched.run`

6) Включите графику:
- `bash scripts/enable_graphics.sh`

7) Проверка:
- `lsmod | grep -E '^nvidia'`
- `dmesg | grep -i nvidia | tail -n 50`
- `nvidia-smi`

## Альтернатива: установка из распакованных исходников
Если не хотите запускать self-extractor:

- Только распаковка и патч (без изменений системы):
  - `sh NVIDIA-Linux-x86_64-470.256.02.run --extract-only --target work/unpack`
  - `patch -Np1 -d work/unpack/kernel < nvidia-470xx-fix-linux-6.12.patch`

- Установка через DKMS из распаковки:
  - `bash scripts/install_from_unpack_kernel.sh --dkms`

- Разовая установка под текущее ядро (без DKMS):
  - `IGNORE_CC_MISMATCH=1 make -C work/unpack/kernel -j$(nproc) modules`
  - `bash scripts/install_from_unpack_kernel.sh`
  - Загрузка модулей: `modprobe nvidia; modprobe nvidia-uvm; modprobe nvidia-modeset; modprobe nvidia-drm modeset=1`

## Нюансы
- Параметр ядра: `nvidia-drm.modeset=1` в GRUB для корректной работы KMS.
- Blacklist nouveau: скрипт создаёт `/etc/modprobe.d/blacklist-nouveau.conf` и пересобирает initramfs.
- GCC mismatch: инсталлятор и DKMS настроены игнорировать рассинхрон версий компилятора; лучше соответствовать версии ядра, но это устраняет падения сборки.
- ACPI на некоторых ноутбуках: возможны сообщения AE_AML_BUFFER_LIMIT при `_ROM` — это баг прошивки, на работу не влияет.
- Secure Boot: для DKMS модули должны быть подписаны, либо отключите Secure Boot.

## Очистка
- Удалить рабочую папку: `rm -rf work`
- Удалить драйвер: `sudo nvidia-installer --uninstall || true`
- Включить графику: `bash scripts/enable_graphics.sh`

## Публикация релиза (GitHub)
- Тег: `git tag v470.256.02-linux-6.12 && git push origin v470.256.02-linux-6.12`
- Сборка .run: `bash scripts/build_patched_run.sh`
- Чексуммы: `sha256sum work/NVIDIA-Linux-x86_64-470.256.02-patched.run > SHA256SUMS`
- Релиз (через gh):
  - `gh release create v470.256.02-linux-6.12 -t "NVIDIA 470.256.02 for Linux 6.12" -n "Патчи + скрипты DKMS"`
  - `gh release upload v470.256.02-linux-6.12 work/NVIDIA-Linux-x86_64-470.256.02-patched.run SHA256SUMS`

> Бинарники NVIDIA — собственность NVIDIA. В git храним только патчи и скрипты; публикуйте `.run` только при соответствии условиям лицензии.

