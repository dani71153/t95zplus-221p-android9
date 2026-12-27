# Diagnóstico detallado

Registro de cómo se encontró la causa, con los comandos usados y la salida relevante.
Las direcciones MAC se han recortado.

## 1. Estado inicial

```
$ adb shell dumpsys bluetooth_manager
Bluetooth Status
  enabled: false
  state: OFF
  address: null
Bluetooth never enabled!
```

## 2. Qué chip tiene realmente la caja

El Wi-Fi/BT va por SDIO. El ID del dispositivo identifica el módulo:

```
$ adb shell cat /sys/bus/sdio/devices/*/uevent
DRIVER=bcmsdh_sdmmc
SDIO_ID=02D0:A9BF          # 02D0 = Broadcom, A9BF = BCM4345 (módulo AP6255)
```

El Wi-Fi funciona porque el firmware carga el driver Broadcom correcto (`dhd.ko`).
El firmware del Bluetooth para este chip también está: `/vendor/etc/bluetooth/BCM4345C0.hcd`.

## 3. Qué driver de Bluetooth trae el firmware

Solo hay uno, y es de Qualcomm:

```
$ adb shell strings /vendor/lib/libbt-vendor.so | grep rome
rome_soc_init
rome_attach_rampatch
rome_download_tlv_file
...
$ adb shell getprop qcom.bluetooth.soc
rome_uart
```

## 4. Qué pasa al encender Bluetooth

```
bt_vendor: userial vendor open: opening /dev/ttyS1
bt_vendor:  rome_soc_init
bt_vendor: frame_hci_cmd_pkt: Sending EDL_PATCH_VER_REQ_CMD
bt_vendor: It is not VS event !! ret: 1, EVT: 14
bt_vendor: Failed to attach the patch payload to the Controller!
bt_vendor: rome_soc_init: Fail to get Rome Version (0xffffff92)
android.hardware.bluetooth@1.0-impl: Open: fd_count -1 is invalid!
F : [FATAL:hci_layer_android.cc(78)] Check failed: status == Status::SUCCESS.
F libc: Fatal signal 6 (SIGABRT) ... (hci_thread), pid ... (droid.bluetooth)
```

El driver Qualcomm le manda al chip un comando propio de Qualcomm (`EDL_PATCH_VER_REQ`).
El chip Broadcom responde con un evento HCI estándar (EVT 0x0E, *Command Complete*) en lugar
del evento *vendor specific* que espera el driver, la inicialización falla y el servicio
`com.android.bluetooth` aborta. Android lo reintenta en bucle.

## 5. De dónde sale el driver correcto

Firmware de fábrica de la T95Z Plus: `v1016-EB-AGCF-LPDDR3-2G` (Android 7.1.2,
`ro.build.display.id=T5ZPLP1016`, `ro.product.board=q201_6255`).

```
python scripts/aml_unpack.py aml_upgrade_package.img out system
7z e out/system.ext4 vendor/lib/libbt-vendor.so
```

```
$ file libbt-vendor.so
ELF 32-bit LSB shared object, ARM, EABI5, for Android 25, stripped
$ strings libbt-vendor.so | grep -E 'BCM|hcd|tty'
BCM4325
.hcd
/dev/ttyS1
/etc/bluetooth/bt_vendor.conf
/etc/bluetooth/
```

Dependencias (`DT_NEEDED`): `libc libdl libcutils liblog libbinder libsystemcontrolservice libutils libc++ libm`.
Todas existen en el SlimBOX (las de sistema en `/system/lib` y VNDK, `libsystemcontrolservice.so` en `/vendor/lib`).
La interfaz `bt_vendor_lib.h` que usa el HAL `android.hardware.bluetooth@1.0-impl` no cambió entre
Android 7 y 9, así que un `libbt-vendor.so` de Android 7 carga sin problemas en el HAL de Android 9.

## 6. El detalle de la ruta del firmware

Con solo reemplazar la librería, el Bluetooth ya enciende, pero el log muestra:

```
bt_vnd_conf: Attempt to load conf from /etc/bluetooth/bt_vendor.conf
bt_vnd_conf: vnd_load_conf file >/etc/bluetooth/bt_vendor.conf< not found
bt_hwcfg: vendor lib preload failed to locate firmware patch file
```

La ruta de la config está fija dentro de la librería (`/etc/bluetooth/` = `/system/etc/bluetooth/`).
En Android 7 los `.hcd` vivían ahí; en este SlimBOX están en `/vendor/etc/bluetooth/`.
Por eso el fix también pone un `bt_vendor.conf` en `/system/etc/bluetooth/` con:

```
FwPatchFilePath = /vendor/etc/bluetooth/
```

## 7. Resultado

```
bt_vnd_conf: Attempt to load conf from /etc/bluetooth/bt_vendor.conf
bt_hwcfg: bt vendor lib: set UART baud 2000000
bt_hwcfg: Chipset BCM4345C0
bt_hwcfg: Found patchfile: /vendor/etc/bluetooth//BCM4345C0.hcd
bt_hwcfg: Settlement delay -- 200 ms
bt_hwcfg: vendor lib fwcfg completed
BluetoothAdapterService: updateAdapterState() - Broadcasting state ON

$ adb shell dumpsys bluetooth_manager
  enabled: true
  state: ON
```

## 8. Sobre el display LED del frente

El firmware original lo manejaba con un driver de kernel de Sunvell (`/dev/qbled_dev`, más
`/system/bin/FD628_Demo` y `libqbled.so`). Ese driver vive dentro del kernel 3.14 de Android 7 y no se puede portar.

El SlimBOX específico de T95Z Plus usa **OpenVFD**:

```
insmod /vendor/lib/modules/openvfd.ko vfd_gpio_clk=0,71,0 vfd_gpio_dat=0,72,0 vfd_gpio_stb=0,70,0 \
  vfd_chars=0,1,2,3,4 vfd_dot_bits=0,1,2,3,4,5,6 vfd_display_type=0x01,0x00,0x00,0x00
```

El módulo (vermagic `4.9.y`) carga en el SlimBOX H96 Pro, pero el driver solo se enlaza a un nodo
`openvfd` del *device tree*, que el DTB de H96 Pro no tiene, y el kernel no admite overlays
(`# CONFIG_OF_OVERLAY is not set`). Activarlo exige editar `/dev/dtb`, con riesgo de que la caja no arranque,
o instalar el SlimBOX de T95Z Plus, que tampoco se recomienda en esta placa sin más validación
(ver [hardware.md](hardware.md#memoria-ddr-y-estabilidad)). El procedimiento posible, no probado, está en [leds.md](leds.md).
