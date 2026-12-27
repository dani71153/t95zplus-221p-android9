#!/usr/bin/env bash
# Instala el fix de Bluetooth Broadcom (AP6255 / BCM4345C0) en una T95Z Plus
# con SlimBOX ATV 9 para H96 Pro. Se ejecuta en el PC, con la caja conectada por ADB.
# Requisitos: adb en el PATH, caja con root (su) y depuración ADB activada.
set -euo pipefail
export MSYS_NO_PATHCONV=1   # evita que Git Bash en Windows reescriba las rutas /sdcard, /vendor...

HERE="$(cd "$(dirname "$0")/.." && pwd)"
LIB="$HERE/fix/vendor/lib/libbt-vendor.so"
CONF="$HERE/fix/vendor/etc/bluetooth/bt_vendor.conf"
EXPECTED_SHA="68dc5f64c68d7bba98379a2392b681a1bc376f1d7a6ad6db2b38e1649dfa9dd3"

say() { printf '\n==> %s\n' "$*"; }

say "Comprobando el archivo del fix"
got="$(sha256sum "$LIB" | cut -d' ' -f1)"
[ "$got" = "$EXPECTED_SHA" ] || { echo "SHA256 no coincide ($got). Abortando."; exit 1; }

say "Comprobando la caja"
adb get-state >/dev/null
adb shell "su -c id" | grep -q "uid=0" || { echo "Sin root (su). Abortando."; exit 1; }
chip="$(adb shell "cat /sys/bus/sdio/devices/*/uevent 2>/dev/null" | grep -o 'SDIO_ID=02D0:A9BF' | head -1 || true)"
[ -n "$chip" ] || { echo "No se detectó el chip Broadcom 02D0:A9BF (AP6255). Este fix no es para esta caja."; exit 1; }
echo "Chip AP6255 / BCM4345 detectado."
adb shell "ls /vendor/etc/bluetooth/BCM4345C0.hcd" >/dev/null || { echo "Falta /vendor/etc/bluetooth/BCM4345C0.hcd"; exit 1; }

say "Respaldando el driver actual en /sdcard/bt-fix-backup/ y en ./backup/"
adb shell "su -c 'mkdir -p /sdcard/bt-fix-backup; [ -f /sdcard/bt-fix-backup/libbt-vendor.so ] || cp /vendor/lib/libbt-vendor.so /sdcard/bt-fix-backup/; [ -f /sdcard/bt-fix-backup/bt_vendor.conf ] || cp /vendor/etc/bluetooth/bt_vendor.conf /sdcard/bt-fix-backup/'"
mkdir -p "$HERE/backup"
adb pull /sdcard/bt-fix-backup/. "$HERE/backup/" >/dev/null

say "Copiando archivos a la caja"
adb push "$LIB"  /data/local/tmp/libbt-vendor.so >/dev/null
adb push "$CONF" /data/local/tmp/bt_vendor.conf  >/dev/null

say "Instalando (remontando /vendor y / en escritura)"
adb shell "su -c '
set -e
mount -o rw,remount /vendor 2>/dev/null || mount -o rw,remount /
cp /data/local/tmp/libbt-vendor.so /vendor/lib/libbt-vendor.so
cp /data/local/tmp/bt_vendor.conf  /vendor/etc/bluetooth/bt_vendor.conf
chown root:root /vendor/lib/libbt-vendor.so /vendor/etc/bluetooth/bt_vendor.conf
chmod 644 /vendor/lib/libbt-vendor.so /vendor/etc/bluetooth/bt_vendor.conf
chcon u:object_r:vendor_file:s0 /vendor/lib/libbt-vendor.so
chcon u:object_r:vendor_configs_file:s0 /vendor/etc/bluetooth/bt_vendor.conf
mount -o rw,remount /
cp /data/local/tmp/bt_vendor.conf /system/etc/bluetooth/bt_vendor.conf
chmod 644 /system/etc/bluetooth/bt_vendor.conf
chcon u:object_r:system_file:s0 /system/etc/bluetooth/bt_vendor.conf
sync
mount -o ro,remount / 2>/dev/null || true
mount -o ro,remount /vendor 2>/dev/null || true
rm -f /data/local/tmp/libbt-vendor.so /data/local/tmp/bt_vendor.conf
'"

say "Reiniciando el servicio de Bluetooth"
adb shell "svc bluetooth disable" || true
sleep 2
adb shell "su -c 'stop vendor.bluetooth-1-0; start vendor.bluetooth-1-0'"
adb logcat -c
adb shell "svc bluetooth enable"
sleep 15

say "Verificando"
adb shell "dumpsys bluetooth_manager 2>/dev/null | sed -n '2,3p'"
adb logcat -d | grep -E "bt_hwcfg: (Chipset|Found patchfile|vendor lib fwcfg)" || true
echo
echo "Si ves 'state: ON' y 'Found patchfile ... BCM4345C0.hcd', el fix quedó instalado."
