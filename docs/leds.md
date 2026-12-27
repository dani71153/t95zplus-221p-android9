# Fix del display LED (reloj frontal)

> **Estado: probado en una caja** (T95Z Plus 221P V1.1 con SlimBOX ATV 9.20 de H96 Pro, 28 dic 2026).
> Arranca normal y el reloj muestra la hora bien.
>
> Aun así, el paso 4 escribe el device tree. Si en otra caja sale mal, puede no arrancar, y entonces solo queda
> reinstalar con USB Burning Tool. Ten a mano el firmware para volver ([README → Archivos de firmware](../README.md#archivos-de-firmware)).

## Por qué no funciona hoy

| | Firmware de fábrica (A7) | SlimBOX 9.21 T95Z Plus | SlimBOX 9.20 H96 Pro (instalado) |
|---|---|---|---|
| Driver del display | `/dev/qbled_dev`, dentro del kernel 3.14 de Sunvell | módulo **OpenVFD** (`openvfd.ko`) | ninguno |
| Servicio | `FD628_Demo` + `libqbled.so` | `OpenVFDService` | ninguno |
| Nodo `openvfd` en el device tree | no aplica | **sí** | **no** |

El driver de fábrica no se puede pasar a otro kernel. OpenVFD sí: es un driver libre (GPL, de Arthur Liberman)
y el `openvfd.ko` del SlimBOX 9.21 está compilado para el mismo kernel (`vermagic=4.9.y SMP preempt mod_unload modversions ARMv7`).

## Lo que se comprobó antes de aplicarlo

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

## Resultado en la caja

1. DTB original respaldado: SHA-256 `7412b8314db641486cf8f978756b817e02f0b9648f8302a1c27521158839d459` (58 997 bytes útiles).
2. DTB con el nodo: SHA-256 `ba079630c1432d60dd7beccc685fc35342fb9f8b5ef5c0a573407c898c46bf02` (59 077 bytes).
   Tras escribirlo en `/dev/dtb`, la relectura coincidió byte a byte.
3. Reinicio: arranque completo (`sys.boot_completed=1`) en unos 40 s.
4. Después del reinicio:
   ```
   /proc/device-tree/openvfd/compatible = open,vfd
   OpenVFD: "periphs-banks" chip found.  base = 401, pin count = 100, pin = 71, offset = 472
   OpenVFD: "periphs-banks" chip found.  base = 401, pin count = 100, pin = 72, offset = 473
   OpenVFD: "periphs-banks" chip found.  base = 401, pin count = 100, pin = 70, offset = 471
   OpenVFD: Select FD628 controller
   OpenVFD: SPI 3-wire interface intialized (LSB mode)
   /dev/openvfd  y  /sys/class/leds/openvfd/  presentes
   init.svc.OpenVFDService = running
   ```
5. **El reloj frontal enciende y muestra la hora correctamente.** Bluetooth sigue funcionando.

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

## Procedimiento

Automático: `bash scripts/install-leds.sh RUTA/openvfd.ko RUTA/OpenVFDService`. A mano:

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

Si la caja **no arranca** tras el paso 4, solo queda reinstalar con USB Burning Tool.

Con script: `bash scripts/revert-leds.sh`.

## Notas

- `/dev/dtb` acepta la escritura del DTB plano (sin el relleno `0xFF`); el driver de Amlogic lo guarda en la eMMC.
  La relectura devuelve el DTB nuevo seguido de relleno.
- Si se reinstala el SlimBOX, se sobrescriben el DTB y `/vendor`, y hay que volver a aplicar el fix.
- `OpenVFDService` solo depende de `libc`, `libm` y `libdl`. Lee `/dev/openvfd`, `/sys/class/leds/openvfd/*`,
  la temperatura y el estado de red.
