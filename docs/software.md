# Software

## Sistema instalado en la caja (donde se aplicó el fix)

| Propiedad | Valor |
|---|---|
| ROM | **slimBOXtv ATV 9.20** (versión para H96 Pro) |
| Build | `PI.2603 release-keys`, incremental `20200806`, compilada el 6 ago 2020 |
| Android | 9 (Pie), parche de seguridad 2018-08-05 |
| Kernel | Linux 4.9.113, SMP PREEMPT, ARMv7 (espacio de usuario 32 bits) |
| Identidad | `ro.product.vendor.model=H96pro`, `ro.product.board=Sunwell_T95ZPLUS` |
| Root | sí (`su`), SELinux en modo permisivo |
| Launcher | Google TV Launcher (`com.google.android.tvlauncher`) |
| Particiones | 17, incluidas `vendor`, `odm`, `product`, `dtbo` y `vbmeta` |

Driver de Bluetooth original: `/vendor/lib/libbt-vendor.so`, 69 764 bytes, Qualcomm "rome",
SHA-256 `d9c0f2580ced0862ff6dcb00d70e281182207ebae1599e32bb2a201c7124c84a`.

## Firmwares analizados

Nombres exactos y SHA-256 de los archivos: ver [README → Archivos de firmware](../README.md#archivos-de-firmware).

| Firmware | Qué es | Uso en este repo |
|---|---|---|
| `v1016-EB-AGCF-LPDDR3-2G.rar` → `aml_upgrade_package.img` | Firmware de fábrica de la T95Z Plus. Android 7.1.2, `T5ZPLP1016`, placa `q201_6255`. Árboles de 1 GB y 2 GB. | De aquí sale el `libbt-vendor.so` Broadcom del fix. |
| `sbx_sunvell_t95z_plus_2_16_atv_9_21.zip` | slimBOXtv ATV 9.21 para T95Z Plus (2/16). Trae OpenVFD y un `libbt-vendor.so` Broadcom de Android 9 (37 020 bytes). | Solo análisis. Su kernel es idéntico al instalado. No se instaló (ver [hardware.md](hardware.md#memoria-ddr-y-estabilidad)). |

### Dos drivers Broadcom posibles

| | Firmware de fábrica (A7) | SlimBOX 9.21 T95Z (A9) |
|---|---|---|
| Tamaño | 30 548 bytes | 37 020 bytes |
| SHA-256 | `68dc5f64…a9dd3` | `6d52b3a1…282d0` |
| Objetivo | Android 25 (7.1) | Android 28 (9) |
| Config que lee | `/etc/bluetooth/bt_vendor.conf` (ruta fija) | `/vendor/etc/bluetooth/bt_vendor.conf` |
| **Probado en la caja** | **Sí: enciende, carga `BCM4345C0.hcd` y busca dispositivos** | No |

Este repo usa el de **fábrica** porque es el que se probó en el hardware. El de Android 9 es una alternativa
razonable, pero no se ha probado.

## Herramientas usadas

| Herramienta | Versión | Para qué |
|---|---|---|
| Android Debug Bridge (`adb`) | 1.0.41 (platform-tools 37.0.2) | Acceso a la caja, logs, instalación |
| 7-Zip | 26.04 | Extraer el RAR/ZIP y leer imágenes ext4 sin montarlas |
| Python | 3.11 | `scripts/aml_unpack.py`: lee `aml_upgrade_package.img` (v2) y convierte imágenes *sparse* a ext4 |
| FFmpeg | 9.0 (gyan.dev) | Generar los videos de prueba HEVC 8/10-bit y H.264 |
| Vimu Media Player | instalado en la caja | Reproducir las pruebas con decodificación por hardware |
| `strings`, `file`, `sha256sum`, `md5sum` | Git Bash | Identificar binarios y verificar copias |
| Git, Git LFS | 2.55 / 3.7 | Este repositorio |

No se ejecutó en el PC ningún binario de los firmwares.

## Otros ajustes hechos en la misma caja (fuera del fix)

No los hace `install.sh`. Se documentan como referencia:

| Ajuste | Antes | Después | Por qué |
|---|---|---|---|
| Caché del servidor de Stremio | 0 (solo RAM) | 5 GB en disco | Con 2 GB de RAM, sin caché en disco el video se corta más |
| Perfil de torrent de Stremio | Default (55 conexiones, ~28 Mbps máx.) | Fast (200 conexiones, sin límite práctico) | Mejor carga en torrents con pocos peers |
| Torrentio | sin filtros | `qualityfilter=brremux,hdrall,dolbyvision,dolbyvisionwithhdr,4k,scr,cam,unknown` | Solo 1080p o menos, y evita fuentes 4K |
| `com.android.launcher3` | habilitado, ~33 MB de RAM | deshabilitado (`pm disable-user`) | Launcher de respaldo sin uso; reversible con `pm enable` |
| `com.google.android.tvrecommendations` | habilitado, ~19 MB | deshabilitado (`pm disable-user`) | Solo genera sugerencias de Google en el inicio |
| Launcher | Google TV | TV Launcher (F-Droid) | Un tercio de la RAM y ~0 % de CPU; ver [launchers.md](launchers.md) |
| Zona horaria | `Europe/Moscow` (la del SlimBOX, que es ruso) | la local (`service call alarm 3 s16 Continente/Ciudad`, p. ej. `America/Mexico_City`) | La caja mostraba la hora de Moscú; la hora UTC ya estaba bien sincronizada |

Los ajustes del servidor de Stremio se aplican por su API local:

```bash
adb forward tcp:11470 tcp:11470
curl -X POST -H "Content-Type: application/json" \
  -d '{"cacheSize":5368709120,"btMaxConnections":200,"btHandshakeTimeout":10000,"btRequestTimeout":2000,"btDownloadSpeedSoftLimit":25165824,"btDownloadSpeedHardLimit":79691776,"btMinPeersForStable":10}' \
  http://127.0.0.1:11470/settings
```

## Respaldos

Antes de este trabajo se respaldaron 20 particiones de la caja por ADB (sin `data`, `cache` ni RPMB), con su SHA-256.
**No están en este repo**: algunas (`reserved`, `env`, `metadata`) contienen datos propios del aparato, y una copia de
particiones no es una recuperación probada por USB Burning Tool.
