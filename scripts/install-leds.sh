#!/usr/bin/env bash
# Activa el display LED (reloj frontal, FD628) de la T95Z Plus 221P con SlimBOX ATV 9.20 de H96 Pro.
# Uso:  bash scripts/install-leds.sh RUTA/openvfd.ko RUTA/OpenVFDService
# Los dos binarios salen del SlimBOX 9.21 de T95Z Plus (ver docs/leds.md).
# Probado en una caja: arranca normal y el reloj muestra la hora.
set -euo pipefail
export MSYS_NO_PATHCONV=1

[ $# -eq 2 ] || { echo "Uso: $0 openvfd.ko OpenVFDService"; exit 1; }
KO="$1"; SVC="$2"
HERE="$(cd "$(dirname "$0")/.." && pwd)"
RC="$HERE/fix-leds/vendor/etc/init/openvfd.rc"
KO_SHA="2fd2fd2cebd01292678e243ff77dc3b035b3ef91e5269f9196a33d154bfaea01"
SVC_SHA="9302669f195f50b79b56eec3f1be68dc239db0cb5953f0df64e15f7a98a1ad64"
WORK="$HERE/backup"; mkdir -p "$WORK"

say() { printf '\n==> %s\n' "$*"; }

say "Comprobando los binarios"
[ "$(sha256sum "$KO"  | cut -d' ' -f1)" = "$KO_SHA" ]  || { echo "openvfd.ko no coincide"; exit 1; }
[ "$(sha256sum "$SVC" | cut -d' ' -f1)" = "$SVC_SHA" ] || { echo "OpenVFDService no coincide"; exit 1; }

say "Comprobando la caja"
adb shell "su -c id" | grep -q "uid=0" || { echo "Sin root (su)."; exit 1; }
adb shell "uname -r" | grep -q "^4\.9\." || { echo "El kernel no es 4.9.x; openvfd.ko no es compatible."; exit 1; }
if adb shell "ls /proc/device-tree/openvfd" >/dev/null 2>&1; then
  echo "El device tree ya tiene el nodo openvfd; solo se instalan módulo y servicio."
  NEED_DTB=0
else
  NEED_DTB=1
fi

say "Respaldando el DTB actual (caja: /sdcard/dtb-original.bin, PC: backup/dtb-original.bin)"
adb shell "su -c '[ -f /sdcard/dtb-original.bin ] || dd if=/dev/dtb of=/sdcard/dtb-original.bin 2>/dev/null'"
adb pull /sdcard/dtb-original.bin "$WORK/dtb-original.bin" >/dev/null
python -c "import sys" 2>/dev/null || { echo "Falta Python 3"; exit 1; }

say "Instalando módulo, servicio y arranque en /vendor"
adb push "$KO"  /data/local/tmp/openvfd.ko >/dev/null
adb push "$SVC" /data/local/tmp/OpenVFDService >/dev/null
adb push "$RC"  /data/local/tmp/openvfd.rc >/dev/null
adb shell "su -c '
set -e
mount -o rw,remount /vendor 2>/dev/null || mount -o rw,remount /
cp /data/local/tmp/openvfd.ko /vendor/lib/modules/openvfd.ko
cp /data/local/tmp/OpenVFDService /vendor/bin/OpenVFDService
cp /data/local/tmp/openvfd.rc /vendor/etc/init/openvfd.rc
chown root:root /vendor/lib/modules/openvfd.ko /vendor/bin/OpenVFDService /vendor/etc/init/openvfd.rc
chmod 644 /vendor/lib/modules/openvfd.ko /vendor/etc/init/openvfd.rc
chmod 755 /vendor/bin/OpenVFDService
chcon u:object_r:vendor_file:s0 /vendor/lib/modules/openvfd.ko /vendor/bin/OpenVFDService
chcon u:object_r:vendor_configs_file:s0 /vendor/etc/init/openvfd.rc
sync
mount -o ro,remount /vendor 2>/dev/null || true
rm -f /data/local/tmp/openvfd.ko /data/local/tmp/OpenVFDService /data/local/tmp/openvfd.rc
'"

if [ "$NEED_DTB" = 1 ]; then
  say "Generando el DTB con el nodo openvfd"
  python "$HERE/scripts/dtb_add_openvfd.py" "$WORK/dtb-original.bin" "$WORK/dtb-openvfd.bin"
  want="$(sha256sum "$WORK/dtb-openvfd.bin" | cut -d' ' -f1)"
  size="$(wc -c < "$WORK/dtb-openvfd.bin" | tr -d ' ')"

  say "Escribiendo el DTB y verificándolo"
  adb push "$WORK/dtb-openvfd.bin" /data/local/tmp/dtb-openvfd.bin >/dev/null
  got="$(adb shell "su -c 'dd if=/data/local/tmp/dtb-openvfd.bin of=/dev/dtb 2>/dev/null; sync; dd if=/dev/dtb 2>/dev/null | head -c $size | sha256sum'" | cut -d' ' -f1 | tr -d '\r')"
  adb shell "rm -f /data/local/tmp/dtb-openvfd.bin"
  if [ "$got" != "$want" ]; then
    echo "La relectura del DTB no coincide. Restaurando el original y abortando."
    adb shell "su -c 'dd if=/sdcard/dtb-original.bin of=/dev/dtb 2>/dev/null; sync'"
    exit 1
  fi
  echo "DTB escrito y verificado."
fi

say "Reiniciando"
adb reboot
sleep 20
for _ in $(seq 1 40); do
  [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')" = "1" ] && break
  sleep 5
done

say "Verificando"
adb shell "su -c 'ls /dev/openvfd; getprop init.svc.OpenVFDService; dmesg | grep -E \"OpenVFD: (Select|SPI)\"'" || true
echo
echo "Si ves /dev/openvfd, 'running' y 'Select FD628 controller', el reloj debería mostrar la hora."
