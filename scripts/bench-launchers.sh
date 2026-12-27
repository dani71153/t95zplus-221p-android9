#!/usr/bin/env bash
# Mide CPU y RAM de launchers de Android TV en la caja, por ADB.
# Para cada launcher: lo pone como pantalla de inicio, espera 25 s, mide en reposo,
# simula 20 pulsaciones de flechas y mide navegando.
#
# Uso:
#   bash scripts/bench-launchers.sh paquete/.Actividad [paquete/.Actividad ...]
# Ejemplo:
#   bash scripts/bench-launchers.sh com.google.android.tvlauncher/.MainActivity com.tvlauncher/.MainActivity
#
# Para ver las actividades de inicio disponibles:
#   adb shell cmd package query-activities --brief -a android.intent.action.MAIN -c android.intent.category.HOME
#
# Importante: abre cada launcher a mano una vez antes de medir, para pasar su asistente de primer uso
# y ponerle apps. Si no, se mide el asistente y no la pantalla de inicio.
# Al terminar, el último launcher de la lista queda como pantalla de inicio.
set -uo pipefail
export MSYS_NO_PATHCONV=1
[ $# -ge 1 ] || { sed -n '2,15p' "$0"; exit 1; }

PKGS=""; for a in "$@"; do PKGS="$PKGS ${a%%/*}"; done

cpu_of() {  # %CPU del paquete y de surfaceflinger en una muestra de 1 s
  adb shell "top -b -n 1 -d 1" | tr -d '\r' | awk -v p="$1" '
    $NF ~ p {a+=$9} $NF=="surfaceflinger" {s+=$9} END {printf "%.0f %.0f", a, s}'
}

printf "%-34s %-26s %-26s %-10s %s\n" "launcher" "reposo (launcher/sf)" "navegando (launcher/sf)" "RAM" "RAM libre"
for act in "$@"; do
  pkg="${act%%/*}"
  for o in $PKGS; do adb shell am force-stop "$o"; done
  adb shell "cmd package set-home-activity $act" >/dev/null
  adb shell input keyevent KEYCODE_HOME
  sleep 25
  il=0; is=0
  for _ in 1 2 3 4 5 6; do read l s < <(cpu_of "$pkg"); il=$((il+l)); is=$((is+s)); done
  pss=$(adb shell "dumpsys meminfo $pkg" | tr -d '\r' | awk '/TOTAL/ {print $2; exit}')
  ( for k in 22 22 22 22 20 21 21 21 21 19 22 22 22 22 20 21 21 21 21 19; do adb shell input keyevent $k; sleep 0.5; done ) &
  nl=0; ns=0
  for _ in 1 2 3 4 5; do read l s < <(cpu_of "$pkg"); nl=$((nl+l)); ns=$((ns+s)); done
  wait
  avail=$(adb shell "grep MemAvailable /proc/meminfo" | awk '{print int($2/1024)}')
  printf "%-34s %-26s %-26s %-10s %s\n" "$pkg" "$((il/6))% / $((is/6))%" "$((nl/5))% / $((ns/5))%" "$((${pss:-0}/1024)) MB" "$avail MB"
done
echo
echo "sf = surfaceflinger (compositor gráfico). Un launcher que no redibuja en reposo debe dar ~0 % en ambos."
