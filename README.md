# Fix de Bluetooth para T95Z Plus con SlimBOX ATV 9 (firmware de H96 Pro)

Hace funcionar el Bluetooth en una **Sunvell T95Z Plus** (Amlogic S912, módulo Wi-Fi/BT **AP6255 / Broadcom BCM4345**)
que tiene instalado **slimBOXtv ATV 9.20** en su versión para **H96 Pro**.

| | |
|---|---|
| Caja | Sunvell T95Z Plus, placa **221P V1.1**, Amlogic S912 (`gxm`), 2 GB LPDDR3, eMMC 16 GB |
| Sistema | slimBOXtv ATV 9.20, Android 9, kernel 4.9.113 (aparece como modelo `H96pro`) |
| Chip Wi-Fi/BT | AP6255, SDIO `02D0:A9BF`, Bluetooth `BCM4345C0` por `/dev/ttyS1` |
| Síntoma | Bluetooth no enciende; el interruptor vuelve solo a apagado |
| Estado | Probado: Bluetooth enciende, carga el firmware del chip y busca dispositivos |

## El problema, en corto

El firmware trae **el driver de Bluetooth de otro fabricante**. `/vendor/lib/libbt-vendor.so` es el driver de
**Qualcomm** (QCA6174, "rome"), pero el chip de la caja es **Broadcom**. Al encender, el driver le habla al chip en
"idioma Qualcomm", el chip no responde lo que se espera y el servicio de Bluetooth se cae:

```
bt_vendor: rome_soc_init: Fail to get Rome Version (0xffffff92)
F : [FATAL:hci_layer_android.cc(78)] Check failed: status == Status::SUCCESS.
```

El Wi-Fi sí funciona porque usa su propio driver Broadcom (`dhd.ko`), que es el correcto. El firmware del
Bluetooth para este chip (`BCM4345C0.hcd`) también está en el sistema; solo falta un driver que lo cargue.

## La solución

1. Reemplazar `/vendor/lib/libbt-vendor.so` por el **driver Broadcom** del firmware de fábrica de la T95Z Plus
   (`v1016-EB-AGCF-LPDDR3-2G`, Android 7.1.2, placa `q201_6255`).
2. Ese driver busca su configuración en una ruta fija, `/etc/bluetooth/bt_vendor.conf` (es decir, `/system/etc/bluetooth/`).
   Se le pone ahí un `bt_vendor.conf` que apunta al firmware del chip en `/vendor/etc/bluetooth/`.

Por qué funciona un driver de Android 7 en Android 9: la interfaz entre el HAL de Bluetooth y `libbt-vendor.so`
(`bt_vendor_lib.h`) no cambió, y todas las librerías que necesita existen en el SlimBOX.
El paso a paso del diagnóstico, con los logs, está en [docs/diagnostico.md](docs/diagnostico.md).

## Documentación

| Documento | Contenido |
|---|---|
| [docs/diagnostico.md](docs/diagnostico.md) | Cómo se encontró la causa, con los logs reales, y por qué el display LED no se puede activar así |
| [docs/hardware.md](docs/hardware.md) | Placa, SoC, RAM, eMMC, AP6255, display, análisis de la DDR, notas de estabilidad y pruebas de video |
| [docs/software.md](docs/software.md) | ROM instalada, firmwares analizados, los dos drivers Broadcom posibles, herramientas usadas y otros ajustes de la caja |

## Contenido

```
fix/
  vendor/lib/libbt-vendor.so               driver Broadcom (del firmware de fábrica T95Z Plus)
  vendor/etc/bluetooth/bt_vendor.conf      config con la ruta del firmware
  system/etc/bluetooth/bt_vendor.conf      la misma config, en la ruta que el driver lee
scripts/
  install.sh                               instala el fix por ADB, con respaldo y verificación
  revert.sh                                vuelve al estado original
  aml_unpack.py                            extrae particiones de un aml_upgrade_package.img
docs/
  diagnostico.md                           cómo se encontró la causa, con logs
  hardware.md                              hardware de la caja, DDR y estabilidad
  software.md                              ROM, firmwares, herramientas y otros ajustes
```

`libbt-vendor.so`: SHA-256 `68dc5f64c68d7bba98379a2392b681a1bc376f1d7a6ad6db2b38e1649dfa9dd3`

## Requisitos

- La caja con el SlimBOX de H96 Pro y **root** (`su`), que el SlimBOX trae.
- **Depuración ADB** activada (por red o USB) y `adb` en el PC.
- Un shell bash: Linux, macOS o Git Bash en Windows.

## Instalación

```bash
adb connect IP_DE_LA_CAJA:5555     # si es por red
bash scripts/install.sh
```

El script:

1. Comprueba el SHA-256 del driver y que la caja tenga el chip `02D0:A9BF` y el archivo `BCM4345C0.hcd`.
   Si no, se detiene sin tocar nada.
2. Respalda el driver y la config originales en `/sdcard/bt-fix-backup/` (en la caja) y en `./backup/` (en el PC).
3. Remonta `/vendor` y `/` en escritura, copia los archivos con sus permisos y contextos SELinux, y los vuelve a dejar en solo lectura.
4. Reinicia el servicio de Bluetooth, lo enciende y muestra el resultado.

Debe terminar mostrando algo así:

```
  enabled: true
  state: ON
bt_hwcfg: Chipset BCM4345C0
bt_hwcfg: Found patchfile: /vendor/etc/bluetooth//BCM4345C0.hcd
bt_hwcfg: vendor lib fwcfg completed
```

Después se empareja normal desde *Ajustes → Controles remotos y accesorios*.

### Instalación manual (sin el script)

```bash
adb push fix/vendor/lib/libbt-vendor.so /data/local/tmp/
adb push fix/vendor/etc/bluetooth/bt_vendor.conf /data/local/tmp/
adb shell
su
mkdir -p /sdcard/bt-fix-backup
cp /vendor/lib/libbt-vendor.so /vendor/etc/bluetooth/bt_vendor.conf /sdcard/bt-fix-backup/
mount -o rw,remount /vendor
cp /data/local/tmp/libbt-vendor.so /vendor/lib/
cp /data/local/tmp/bt_vendor.conf /vendor/etc/bluetooth/
chmod 644 /vendor/lib/libbt-vendor.so /vendor/etc/bluetooth/bt_vendor.conf
chcon u:object_r:vendor_file:s0 /vendor/lib/libbt-vendor.so
chcon u:object_r:vendor_configs_file:s0 /vendor/etc/bluetooth/bt_vendor.conf
mount -o rw,remount /
cp /data/local/tmp/bt_vendor.conf /system/etc/bluetooth/
chmod 644 /system/etc/bluetooth/bt_vendor.conf
chcon u:object_r:system_file:s0 /system/etc/bluetooth/bt_vendor.conf
mount -o ro,remount /
stop vendor.bluetooth-1-0; start vendor.bluetooth-1-0
svc bluetooth enable
```

## Revertir

```bash
bash scripts/revert.sh
```

Restaura los archivos de `/sdcard/bt-fix-backup/` y borra la config agregada en `/system/etc/bluetooth/`.

## Notas

- **Actualizaciones:** si se reinstala o actualiza el SlimBOX, se sobrescribe `/vendor` y hay que volver a aplicar el fix.
- **Otras cajas:** el script se niega a instalar si no detecta el chip AP6255 (`02D0:A9BF`). En una caja con otro chip,
  este driver no sirve.
- **¿Y el SlimBOX hecho para T95Z Plus?** Existe (`sbx_sunvell_t95z_plus_*`, en [slimboxtv.ru](https://slimboxtv.ru))
  y trae el driver Broadcom y el display LED. Pero en la placa **221P con LPDDR3** no se recomienda instalarlo sin
  más validación: su cargador configura la DDR a 912 (fábrica: 720) y su DTB se declara de 3 GB.
  Detalles en [docs/hardware.md](docs/hardware.md#memoria-ddr-y-estabilidad). Este fix evita tocar el cargador y el DTB.
- **Display LED del frente:** no se puede activar con este método. La explicación está al final de [docs/diagnostico.md](docs/diagnostico.md#8-sobre-el-display-led-del-frente).

## Sacar el driver uno mismo del firmware de fábrica

Si prefieres no confiar en el binario del repo:

```bash
python scripts/aml_unpack.py aml_upgrade_package.img out system   # desempaqueta y convierte system a ext4
7z e out/system.ext4 vendor/lib/libbt-vendor.so                   # 7-Zip abre imágenes ext4
sha256sum libbt-vendor.so                                         # debe coincidir con el de arriba
```

## Licencia

Los scripts y la documentación son MIT (ver [LICENSE](LICENSE)). `libbt-vendor.so` es un binario de
Broadcom/Sunvell sacado del firmware de fábrica de la T95Z Plus; se incluye solo para hacer funcionar ese mismo
hardware y no está cubierto por la licencia MIT.

Sin garantía: modificar `/vendor` y `/system` es bajo tu responsabilidad. El script respalda antes de tocar nada.
