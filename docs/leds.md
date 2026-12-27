# Posible fix del display LED (reloj frontal) — NO PROBADO

> **Estado: procedimiento propuesto, no probado en hardware.** El paso 3 escribe el device tree de la caja.
> Si sale mal, la caja puede no arrancar, y en esta placa (221P, LPDDR3) **no hay una recuperación probada**
> con USB Burning Tool (ver [hardware.md](hardware.md#memoria-ddr-y-estabilidad)). Hazlo solo si aceptas ese riesgo.

## Por qué no funciona hoy

| | Firmware de fábrica (A7) | SlimBOX 9.21 T95Z Plus | SlimBOX 9.20 H96 Pro (instalado) |
|---|---|---|---|
| Driver del display | `/dev/qbled_dev`, dentro del kernel 3.14 de Sunvell | módulo **OpenVFD** (`openvfd.ko`) | ninguno |
| Servicio | `FD628_Demo` + `libqbled.so` | `OpenVFDService` | ninguno |
| Nodo `openvfd` en el device tree | no aplica | **sí** | **no** |

El driver de fábrica no se puede pasar a otro kernel. OpenVFD sí: es un driver libre (GPL, de Arthur Liberman)
y el `openvfd.ko` del SlimBOX 9.21 está compilado para el mismo kernel (`vermagic=4.9.y SMP preempt mod_unload modversions ARMv7`).

## Lo que ya se comprobó

1. `openvfd.ko` **carga** en el SlimBOX H96 Pro (`insmod`, código de salida 0) con los parámetros de la T95Z Plus.
2. El driver queda registrado (`/sys/bus/platform/drivers/openvfd`), pero **no se enlaza a ningún dispositivo**:
   no aparece `/dev/openvfd` ni `/sys/class/leds/openvfd`.
3. Causa: el driver solo se activa con un nodo `compatible = "open,vfd"` en el device tree. El DTB de H96 Pro no lo
   tiene, y el kernel no permite agregarlo en caliente (`# CONFIG_OF_OVERLAY is not set`).
4. El nodo que falta es mínimo. Este es el del SlimBOX 9.21 de T95Z Plus:
   ```
   openvfd {
       compatible = "open,vfd";
       dev_name   = "openvfd";
       status     = "okay";
   };
   ```
   Los pines no van en el DTB, sino como parámetros del módulo.
5. `scripts/dtb_add_openvfd.py` genera el DTB modificado. Probado sobre una copia del DTB de la caja: el resultado es
   idéntico al original salvo por esas 3 propiedades (1863 → 1866 propiedades, 58 997 → 59 077 bytes).

Lo que **falta probar**: escribir ese DTB en la caja, arrancar con él y ver encenderse el reloj.

## Archivos necesarios

Salen del SlimBOX 9.21 de T95Z Plus (`sbx_sunvell_t95z_plus_2_16_atv_9_21.img`, partición `vendor`).
No se incluyen en el repo; se extraen así:

```bash
python scripts/aml_unpack.py sbx_sunvell_t95z_plus_2_16_atv_9_21.img out vendor
7z e out/vendor.ext4 lib/modules/openvfd.ko bin/OpenVFDService
```

| Archivo | SHA-256 |
|---|---|
| `openvfd.ko` | `2fd2fd2cebd01292678e243ff77dc3b035b3ef91e5269f9196a33d154bfaea01` |
| `OpenVFDService` | `9302669f195f50b79b56eec3f1be68dc239db0cb5953f0df64e15f7a98a1ad64` |

Parámetros de la T95Z Plus (los del SlimBOX 9.21):

```
vfd_gpio_clk=0,71,0 vfd_gpio_dat=0,72,0 vfd_gpio_stb=0,70,0
vfd_chars=0,1,2,3,4 vfd_dot_bits=0,1,2,3,4,5,6 vfd_display_type=0x01,0x00,0x00,0x00
```

## Procedimiento propuesto

En la caja, como root (`adb shell`, luego `su`).

**1. Respaldar el DTB actual** y copiarlo al PC. Sin este archivo no hay vuelta atrás:

```bash
dd if=/dev/dtb of=/sdcard/dtb-original.bin
```
```bash
adb pull /sdcard/dtb-original.bin
```

**2. Generar el DTB con el nodo**, en el PC:

```bash
python scripts/dtb_add_openvfd.py dtb-original.bin dtb-openvfd.bin
adb push dtb-openvfd.bin /sdcard/
```

**3. Instalar el módulo, el servicio y su arranque** (todavía sin tocar el DTB):

```bash
mount -o rw,remount /vendor
cp /sdcard/openvfd.ko /vendor/lib/modules/
cp /sdcard/OpenVFDService /vendor/bin/
chmod 644 /vendor/lib/modules/openvfd.ko; chmod 755 /vendor/bin/OpenVFDService
chcon u:object_r:vendor_file:s0 /vendor/lib/modules/openvfd.ko /vendor/bin/OpenVFDService
cat > /vendor/etc/init/openvfd.rc <<'EOF'
on fs
    insmod /vendor/lib/modules/openvfd.ko vfd_gpio_clk=0,71,0 vfd_gpio_dat=0,72,0 vfd_gpio_stb=0,70,0 vfd_chars=0,1,2,3,4 vfd_dot_bits=0,1,2,3,4,5,6 vfd_display_type=0x01,0x00,0x00,0x00

on property:sys.boot_completed=1
    chmod 0666 /sys/class/leds/openvfd/led_cmd
    chmod 0666 /sys/class/leds/openvfd/led_on
    chmod 0666 /sys/class/leds/openvfd/led_off
    chmod 0666 /sys/class/leds/openvfd/brightness
    start OpenVFDService

service OpenVFDService /vendor/bin/OpenVFDService
    class main
    user root
    group root
    disabled
    oneshot
    seclabel u:r:system_server:s0
EOF
chmod 644 /vendor/etc/init/openvfd.rc
chcon u:object_r:vendor_configs_file:s0 /vendor/etc/init/openvfd.rc
mount -o ro,remount /vendor
```

Este paso solo es inofensivo sin el nodo: el módulo carga y no hace nada, como ya se comprobó.

**4. Escribir el DTB nuevo y reiniciar** (este es el paso con riesgo):

```bash
dd if=/sdcard/dtb-openvfd.bin of=/dev/dtb
sync
reboot
```

**5. Comprobar:**

```bash
ls /dev/openvfd /sys/class/leds/openvfd
dmesg | grep -i openvfd
```

Si existen y el reloj enciende, funcionó.

## Revertir

Si la caja arranca pero el reloj no funciona, o algo va mal:

```bash
dd if=/sdcard/dtb-original.bin of=/dev/dtb; sync
mount -o rw,remount /vendor
rm /vendor/etc/init/openvfd.rc /vendor/lib/modules/openvfd.ko /vendor/bin/OpenVFDService
mount -o ro,remount /vendor
reboot
```

Si la caja **no arranca** tras el paso 4, solo queda reinstalar con USB Burning Tool. En esta placa eso no está
probado, y los firmwares disponibles traen otros parámetros de DDR.

## Dudas abiertas

- Cómo guarda exactamente `/dev/dtb` los datos en la eMMC (copias y suma de comprobación) en este SlimBOX.
  El driver de Amlogic lo gestiona al escribir, pero no se ha verificado en esta caja.
- Que los GPIO 70, 71 y 72 no estén ocupados por otra función en el DTB de H96 Pro. En la T95Z Plus son los del display.
- Si `OpenVFDService` del 9.21 funciona sin otros cambios. Solo depende de `libc`, `libm` y `libdl`, y lee
  `/dev/openvfd`, `/sys/class/leds/openvfd/*`, la temperatura y el estado de red.
