# Hardware

Caja sobre la que se hizo y probó el fix. Los datos salen de la placa, de la caja en funcionamiento (ADB)
y del análisis de los firmwares. Lo que no se pudo confirmar está marcado como tal.

## Resumen

| Componente | Detalle | Fuente |
|---|---|---|
| Modelo comercial | Sunvell **T95Z Plus** | caja / firmware de fábrica (`ro.product.model=T95ZPLUS`) |
| Placa | **221P V1.1** | serigrafía de la placa |
| SoC | Amlogic **S912** (`gxm`), 8 × Cortex-A53, GPU Mali-T820 | `ro.board.platform=gxm` |
| RAM | **2 GB LPDDR3** | nombre del firmware de fábrica (`…-LPDDR3-2G`), `MemTotal` ≈ 1.84 GiB |
| Almacenamiento | eMMC ~16 GB (`mmcblk0`, 30 597 120 sectores, nombre `58A431`, manfid `0xd6`) | `/sys/block/mmcblk0` |
| Wi-Fi / Bluetooth | **AP6255** = Broadcom **BCM4345** (Wi-Fi 802.11ac + BT 4.x) | SDIO `02D0:A9BF`, firmware `fw_bcm43455c0_ag.bin`, `BCM4345C0.hcd` |
| Bus del Bluetooth | UART `/dev/ttyS1`, hasta 2 000 000 baudios | log de `bt_hwcfg` |
| Display frontal | Reloj LED de 4 dígitos con controlador **FD628** | firmware de fábrica (`FD628_Demo`, `/dev/qbled_dev`) y OpenVFD (`Select FD628 controller`) |
| Salida de video | HDMI, en uso a 1080p 60 Hz | `/sys/class/display/mode` |
| Device tree en uso | `gxm_q201_2g` | `/proc/device-tree/amlogic-dt-id` |

## Wi-Fi / Bluetooth (AP6255)

- SDIO, función 1 y 2: `SDIO_ID=02D0:A9BF`, driver de Wi-Fi `bcmsdh_sdmmc` (módulo `dhd.ko`).
- El firmware de Bluetooth del chip es `BCM4345C0.hcd`. El driver lo detecta como `Chipset BCM4345C0`.
- GPIO en el device tree: reinicio de BT, interrupción de Wi-Fi y encendido de Wi-Fi tienen los mismos índices
  (`0x60`, `0x56`, `0x55`) en el DTB de fábrica, en el instalado y en el del SlimBOX 9.21 de T95Z Plus.
  Por eso para arreglar el Bluetooth **no hace falta cambiar el DTB**, solo el driver de espacio de usuario.

## Display LED frontal

- El firmware de fábrica (Android 7.1.2) lo maneja con un driver del kernel de Sunvell que expone `/dev/qbled_dev`,
  más `libqbled.so` y la herramienta `/system/bin/FD628_Demo`.
- El SlimBOX específico de T95Z Plus lo maneja con **OpenVFD** y estos pines:
  `vfd_gpio_clk=0,71,0 vfd_gpio_dat=0,72,0 vfd_gpio_stb=0,70,0 vfd_chars=0,1,2,3,4 vfd_dot_bits=0,1,2,3,4,5,6 vfd_display_type=0x01,0x00,0x00,0x00`.
- En el SlimBOX de H96 Pro no funciona de serie. Con el [fix del LED](leds.md) funciona: OpenVFD detecta el FD628 por SPI de 3 hilos en esos pines.

## Memoria (DDR) y estabilidad

Antes del fix de Bluetooth hubo un análisis aparte de los parámetros de la DRAM, porque la caja tuvo reinicios.
Resultado resumido:

| Imagen | Reloj DDR configurado | Contador 1 µs | Contador 100 ns | Código ODT |
|---|---|---|---|---|
| Fábrica (T5ZPLP1016, Android 7.1.2) | **720** | 360 | 36 | 2 |
| **Instalada** (SlimBOX H96 Pro 9.20) | **768** | 384 | 38 | 0 |
| SlimBOX 9.21 T95Z Plus, arranque | 912 | 456 | 45 | 2 |
| SlimBOX 9.21 T95Z Plus, etapa USB | 792 | 396 | 39 | 2 |

- El cargador instalado configura la DDR un **6,67 % más rápido** que el de fábrica. La caja reporta
  `/sys/class/aml_ddr/freq = 384 MHz` (768 / 2).
- La tabla `ddrs` de 384 bytes difiere en 10 bytes de la de fábrica. Las tablas `ddrt` (336 bytes) y `pll` (64 bytes)
  son idénticas en fábrica e instalada.
- **Solución práctica:** reproducir solo hasta 1080p. Con ese límite la caja funciona estable con el SlimBOX 9.20.
- **No está demostrado** que la DDR sea la causa de los reinicios. Hubo un reinicio tras reproducir HEVC 3840 × 1606 y
  un `kernel_panic` registrado en pstore (fallo en `file_has_perm` a los ~12,8 s del arranque). Eso no distingue entre
  alimentación, RAM, driver u otra causa.
- Por esos valores, **no se recomienda instalar el SlimBOX 9.21 de T95Z Plus** sin confirmar antes que su cargador
  tiene un perfil válido para la placa 221P con LPDDR3: su cargador configura la DDR a 912 y su DTB se declara de 3 GB
  (`gxm_q20x_3g` / `gxm_q201_3g`).

## Decodificación de video

Probado en la caja con videos 1080p a 8 Mbps de 40 s:

| Códec | Decodificador | Fotogramas perdidos |
|---|---|---|
| HEVC 10-bit | `OMX.amlogic.hevc.decoder.awesome` (hardware) | 0 |
| HEVC 8-bit | `OMX.amlogic.hevc.decoder.awesome` (hardware) | 0 |
| H.264 | `OMX.amlogic.avc.decoder.awesome` (hardware) | 0 |

Se evitó probar 4K, porque una fuente 4K HEVC precedió a una cadena de reinicios.
