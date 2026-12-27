#!/usr/bin/env bash
# Revierte el fix: restaura el driver y la config originales desde /sdcard/bt-fix-backup/
set -euo pipefail
export MSYS_NO_PATHCONV=1

adb shell "su -c 'ls /sdcard/bt-fix-backup/libbt-vendor.so /sdcard/bt-fix-backup/bt_vendor.conf'" >/dev/null \
  || { echo "No hay respaldo en /sdcard/bt-fix-backup/. Abortando."; exit 1; }

adb shell "svc bluetooth disable" || true
adb shell "su -c '
set -e
mount -o rw,remount /vendor 2>/dev/null || mount -o rw,remount /
cp /sdcard/bt-fix-backup/libbt-vendor.so /vendor/lib/libbt-vendor.so
cp /sdcard/bt-fix-backup/bt_vendor.conf  /vendor/etc/bluetooth/bt_vendor.conf
chmod 644 /vendor/lib/libbt-vendor.so /vendor/etc/bluetooth/bt_vendor.conf
chcon u:object_r:vendor_file:s0 /vendor/lib/libbt-vendor.so
chcon u:object_r:vendor_configs_file:s0 /vendor/etc/bluetooth/bt_vendor.conf
mount -o rw,remount /
rm -f /system/etc/bluetooth/bt_vendor.conf
sync
mount -o ro,remount / 2>/dev/null || true
mount -o ro,remount /vendor 2>/dev/null || true
stop vendor.bluetooth-1-0; start vendor.bluetooth-1-0
'"
echo "Restaurado el estado original (Bluetooth volverá a no funcionar en esta caja)."
