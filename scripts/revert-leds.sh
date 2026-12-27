#!/usr/bin/env bash
# Revierte el fix del display LED: restaura el DTB original y quita módulo, servicio y arranque.
set -euo pipefail
export MSYS_NO_PATHCONV=1

adb shell "su -c 'ls /sdcard/dtb-original.bin'" >/dev/null \
  || { echo "No está /sdcard/dtb-original.bin. Súbelo desde backup/ antes de revertir."; exit 1; }

adb shell "su -c '
set -e
dd if=/sdcard/dtb-original.bin of=/dev/dtb 2>/dev/null
sync
mount -o rw,remount /vendor 2>/dev/null || mount -o rw,remount /
rm -f /vendor/etc/init/openvfd.rc /vendor/lib/modules/openvfd.ko /vendor/bin/OpenVFDService
sync
mount -o ro,remount /vendor 2>/dev/null || true
'"
echo "Restaurado. Reiniciando..."
adb reboot
