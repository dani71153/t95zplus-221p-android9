# T95Z Plus (placa 221P) con Android 9: qué sistema funciona, fix de Bluetooth y fix del display LED

Guía para la **Sunvell T95Z Plus** (Amlogic S912, placa **221P V1.1**, 2 GB LPDDR3, Wi-Fi/BT **AP6255**):

1. **[Qué sistema operativo funciona](#qué-sistema-operativo-funciona)** en esta placa y con qué límite.
2. **[Fix de Bluetooth](#fix-de-bluetooth)**: probado en la caja.
3. **[Fix del display LED](#fix-del-display-led)**: probado en la caja (escribe el device tree).
4. **[Qué launcher usar](#qué-launcher-usar)**: cuatro launchers medidos en la caja; el de serie no es el mejor.

| | |
|---|---|
| Caja | Sunvell T95Z Plus, placa 221P V1.1, Amlogic S912 (`gxm`), 2 GB LPDDR3, eMMC 16 GB |
| Chip Wi-Fi/BT | AP6255 (Broadcom BCM4345), SDIO `02D0:A9BF`, Bluetooth `BCM4345C0` por `/dev/ttyS1` |
| Sistema probado | slimBOXtv ATV 9.20 para H96 Pro, Android 9, kernel 4.9.113 (aparece como modelo `H96pro`) |

## Qué sistema operativo funciona

| Sistema | Estado en la 221P | Notas |
|---|---|---|
| **slimBOXtv ATV 9.20 (versión H96 Pro)**, build `PI.2603` | ✅ **Funciona**, es el que se usa | Estable reproduciendo **hasta 1080p**. Bluetooth y display LED funcionan con los fixes de este repo ([Bluetooth](#fix-de-bluetooth), [LED](#fix-del-display-led)). |
| Firmware de fábrica `T5ZPLP1016` (Android 7.1.2) | ✅ Funciona (es el original) | Bluetooth y display LED funcionan, pero el sistema es viejo. De aquí sale el driver del fix. |
| slimBOXtv ATV 9.21 para T95Z Plus | ⚠️ **No recomendado**, no se instaló | Trae Bluetooth y LED, pero su cargador configura la DDR a 912 (fábrica 720) y su DTB es de 3 GB. Sin confirmar para 221P/LPDDR3. [Detalles](docs/hardware.md#memoria-ddr-y-estabilidad). |

### Archivos de firmware

| Sistema | Archivo | SHA-256 del archivo | Contenido |
|---|---|---|---|
| **Original de fábrica** (Android 7.1.2, `T5ZPLP1016`) | `v1016-EB-AGCF-LPDDR3-2G.rar` (590 MiB) | `a8f55fcec04cf848494c0cb1e4ac85c3dd623e01aeb1ac3f99ab8b16d634cda3` | Carpeta `v1016-EB-AGCF-LPDDR3-2G/` con `aml_upgrade_package.img` (1.34 GiB, para USB Burning Tool), `u-boot.bin.sd.bin`, `aml_sdc_burn.ini` y `BootcardMaker.exe` |
| **SlimBOX 9.20 H96 Pro** (el que funciona) | *no se conserva el archivo descargado* | — | Se identifica por las propiedades de abajo |
| SlimBOX 9.21 T95Z Plus (no recomendado) | `sbx_sunvell_t95z_plus_2_16_atv_9_21.zip` (783 MiB) | `ab0b53609c6556c5c385125f323478f320980f1988cb2dc1ac1e82b09454dcc1` | `sbx_sunvell_t95z_plus_2_16_atv_9_21.img` (para USB Burning Tool) |

El archivo del SlimBOX de H96 Pro instalado no se guardó. Para encontrar el mismo en [slimboxtv.ru](https://slimboxtv.ru),
estas son sus propiedades, leídas de la caja:

```
ro.product.version     = slimBOXtv ATV 9.20
ro.product.name        = H96pro
ro.build.flavor        = H96pro-userdebug
ro.build.description   = oneday-user 9 PI 2603 release-keys
ro.build.display.id    = PI.2603 release-keys
ro.build.version.incremental = 20200806
ro.build.date          = Thu Aug  6 12:49:58 MSK 2020
ro.product.board       = Sunwell_T95ZPLUS
Kernel                 = Linux 4.9.113 (8 jul 2020)
DTB                    = gxm_q201_2g
```

Es la variante para **H96 Pro (S912)**: Android TV 9, 32 bits, con DTB de 2 GB.

### Límite importante: solo 1080p

Con el SlimBOX 9.20 la caja **se reinicia o se cuelga al reproducir video 2K o 4K** (el primer fallo fue con HEVC
3840 × 1606). **La solución fue no reproducir nada por encima de 1080p.** Desde entonces funciona estable.

- 1080p va bien tanto en **H.264 como en HEVC** (8 y 10 bits), por hardware y sin fotogramas perdidos
  ([pruebas](docs/hardware.md#decodificación-de-video)). El problema es la resolución, no el códec.
- En Stremio, se filtra con Torrentio configurado así:
  ```
  https://torrentio.strem.fun/qualityfilter=brremux,hdrall,dolbyvision,dolbyvisionwithhdr,4k,scr,cam,unknown/manifest.json
  ```
  Otros addons de torrents sin filtro de calidad siguen mostrando 4K; conviene quitarlos.
- La causa de fondo no está confirmada. Una hipótesis es el reloj de la DDR, que el cargador instalado pone un
  6,67 % por encima del de fábrica (768 contra 720). No hay pruebas suficientes para afirmarlo ([análisis](docs/hardware.md#memoria-ddr-y-estabilidad)).

# Fix de Bluetooth

**Estado: probado.** Bluetooth enciende, carga el firmware del chip y busca dispositivos.

## El problema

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

## Sacar el driver uno mismo del firmware de fábrica

Si prefieres no confiar en el binario del repo:

```bash
python scripts/aml_unpack.py aml_upgrade_package.img out system   # desempaqueta y convierte system a ext4
7z e out/system.ext4 vendor/lib/libbt-vendor.so                   # 7-Zip abre imágenes ext4
sha256sum libbt-vendor.so                                         # debe coincidir con el de arriba
```

# Fix del display LED

**Estado: probado.** La caja arranca normal y el reloj frontal muestra la hora bien. El fix escribe el device tree;
lee los riesgos y el procedimiento en **[docs/leds.md](docs/leds.md)** antes de aplicarlo.

En resumen:

- El reloj frontal (controlador **FD628**) lo maneja el driver libre **OpenVFD**. El `openvfd.ko` del SlimBOX 9.21
  de T95Z Plus es del mismo kernel y carga en el 9.20 de H96 Pro.
- Sin más, no se activa: el DTB de H96 Pro no tiene el nodo `compatible = "open,vfd"`, y el kernel no admite overlays.
- `scripts/dtb_add_openvfd.py` genera el DTB con ese nodo (solo agrega 3 propiedades). Después se instalan el módulo
  y `OpenVFDService` (pines CLK 71, DAT 72, STB 70) y se reinicia.

```bash
bash scripts/install-leds.sh RUTA/openvfd.ko RUTA/OpenVFDService   # respalda, instala, escribe y verifica el DTB, reinicia
bash scripts/revert-leds.sh                                         # vuelve al DTB original
```

Los dos binarios no están en el repo; [docs/leds.md](docs/leds.md#archivos-necesarios) explica cómo sacarlos del SlimBOX 9.21.
# Qué launcher usar

Medidos en la caja, con el mismo procedimiento (detalle y método en **[docs/launchers.md](docs/launchers.md)**):

| Launcher | CPU en reposo | CPU navegando | RAM |
|---|---|---|---|
| **TV Launcher** (F-Droid, `com.tvlauncher`) | **1 %** | **1 %** | **26 MB** |
| Couchy Launcher (F-Droid) | 0 % | 23 % | ~60 MB |
| Google TV (de serie) | 3–5 % | 12–21 % | ~75 MB |
| FLauncher | **96 %** | **108 %** | 64 MB |

**Recomendado: TV Launcher.** FLauncher, que muchas guías ponen como "el más liviano", en esta caja redibuja la
pantalla sin parar y ocupa un núcleo entero, y eso hace que el control se sienta lento.
Para medir en tu caja: `bash scripts/bench-launchers.sh paquete/.Actividad ...`.

El mismo documento explica cómo diagnosticar el control remoto. En esta caja, la tecla "arriba" fallaba por el
contacto gastado del control, no por el software.

# Documentación y contenido del repo

| Documento | Contenido |
|---|---|
| [docs/diagnostico.md](docs/diagnostico.md) | Cómo se encontró la causa del fallo de Bluetooth, con los logs reales |
| [docs/launchers.md](docs/launchers.md) | Comparativa medida de launchers, método, ajustes que liberan RAM y diagnóstico del control remoto |
| [docs/leds.md](docs/leds.md) | Fix del display LED: por qué no funcionaba, resultado de la prueba, procedimiento, riesgos y cómo revertir |
| [docs/hardware.md](docs/hardware.md) | Placa, SoC, RAM, eMMC, AP6255, display, análisis de la DDR, notas de estabilidad y pruebas de video |
| [docs/software.md](docs/software.md) | ROM instalada, firmwares analizados, los dos drivers Broadcom posibles, herramientas usadas y otros ajustes de la caja |

## Archivos

```
fix/                                       (Bluetooth)
  vendor/lib/libbt-vendor.so               driver Broadcom (del firmware de fábrica T95Z Plus)
  vendor/etc/bluetooth/bt_vendor.conf      config con la ruta del firmware
  system/etc/bluetooth/bt_vendor.conf      la misma config, en la ruta que el driver lee
fix-leds/
  vendor/etc/init/openvfd.rc               carga openvfd.ko con los pines de la T95Z Plus y arranca el servicio
scripts/
  install.sh                               instala el fix por ADB, con respaldo y verificación
  revert.sh                                vuelve al estado original
  aml_unpack.py                            extrae particiones de un aml_upgrade_package.img
  dtb_add_openvfd.py                       genera un DTB con el nodo openvfd (para el fix del LED)
  bench-launchers.sh                       mide CPU y RAM de launchers en la caja
  install-leds.sh                          instala el fix del LED por ADB, con respaldo y verificación
  revert-leds.sh                           vuelve al DTB original y quita el fix del LED
docs/
  diagnostico.md                           cómo se encontró la causa, con logs
  leds.md                                  fix del display LED
  launchers.md                             comparativa de launchers y diagnóstico del control
  hardware.md                              hardware de la caja, DDR y estabilidad
  software.md                              ROM, firmwares, herramientas y otros ajustes
```

`libbt-vendor.so`: SHA-256 `68dc5f64c68d7bba98379a2392b681a1bc376f1d7a6ad6db2b38e1649dfa9dd3`

# Licencia

Los scripts y la documentación son MIT (ver [LICENSE](LICENSE)). `libbt-vendor.so` es un binario de
Broadcom/Sunvell sacado del firmware de fábrica de la T95Z Plus; se incluye solo para hacer funcionar ese mismo
hardware y no está cubierto por la licencia MIT.

Sin garantía: modificar `/vendor`, `/system` o el device tree es bajo tu responsabilidad.
