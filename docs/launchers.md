# Qué launcher usar en esta caja (medido, no supuesto)

Con 2 GB de RAM y un S912, el launcher influye mucho en la fluidez. Se probaron cuatro **en la propia caja**
(T95Z Plus 221P, SlimBOX ATV 9.20 de H96 Pro), midiendo CPU y RAM en reposo y navegando.

> La primera elección, FLauncher, se hizo por lo que decían las comparativas de internet, que lo ponen como "el más
> liviano". Medido en esta caja resultó **el peor**. Por eso este documento: en estas cajas hay que medir.

## Resultado

| Launcher | Origen | CPU en reposo | CPU navegando | RAM del launcher |
|---|---|---|---|---|
| **TV Launcher** 1.6.3 (`com.tvlauncher`) | [F-Droid](https://f-droid.org/packages/com.tvlauncher) | **1 %** | **1 %** | **26 MB** |
| Couchy Launcher 1.0.6 (`com.conreo.couchytv`) | [F-Droid](https://f-droid.org/packages/com.conreo.couchytv/) | 0 % | 23 % | 58–62 MB |
| Google TV Launcher (`com.google.android.tvlauncher`), el de serie | preinstalado | 3–5 % | 12–21 % | 71–79 MB |
| FLauncher 0.18.0 (`me.efesser.flauncher`) | [GitLab oficial](https://gitlab.com/flauncher/flauncher) | **96 %** | **108 %** | 64 MB |

"CPU" es la suma de núcleos: 100 % equivale a un núcleo completo de los 8. El compositor gráfico (`surfaceflinger`)
subió además a ~35 % con FLauncher, y quedó en 0–4 % con los demás.

**Ganador: TV Launcher.** Usa un tercio de la RAM del de Google y prácticamente no usa CPU. La diferencia se nota a
simple vista: el control responde al instante en la pantalla de inicio.

### Por qué FLauncher va tan mal aquí

FLauncher está hecho con **Flutter**, que dibuja con su propio motor gráfico. En esta caja (GPU Mali-T820, Android 9,
32 bits) **redibuja la pantalla continuamente aunque nada cambie**: ocupa un núcleo entero en reposo y mantiene ocupado
al compositor. Con la CPU así, el control se siente lento e irregular, aunque las pulsaciones lleguen bien.
Cuando FLauncher queda en segundo plano (por ejemplo, dentro de Stremio), baja a 0 %: el problema es solo en la pantalla de inicio.

## Cómo se midió

Script: [`scripts/bench-launchers.sh`](../scripts/bench-launchers.sh).

1. Se pone cada launcher como pantalla de inicio (`cmd package set-home-activity`), cerrando los demás.
2. Se esperan 25 s para que termine de cargar.
3. **Reposo:** 6 muestras de `top` de 1 s. Se suma el %CPU del launcher y el de `surfaceflinger`.
4. **Navegando:** se envían 20 flechas (una cada 0,5 s) y se toman 5 muestras a la vez.
5. **RAM:** el PSS total del launcher (`dumpsys meminfo`).

Detalles para que la comparación sea justa:
- Antes de medir, se abrió cada launcher una vez para pasar su asistente de primer uso. La primera medición de
  TV Launcher salió mal (56 %) porque se midió su pantalla de "Select Apps".
- TV Launcher se midió con 8 apps en la cuadrícula. Vacío daba 0 % y 14 MB, una cifra demasiado optimista.
- Google TV y Couchy se midieron dos veces; los rangos de la tabla son esas dos mediciones.

Se descartó **Lite TV** (GitHub, SamiGamin/LAUNCHER_LITE_TV): el proyecto no tiene licencia ni historial y no se
pudo verificar su origen. ATV Launcher y Projectivy no se probaron porque solo están en Play Store y la caja no tiene
cuenta de Google; las reseñas los describen como más pesados.

## Instalar TV Launcher y dejarlo como inicio

```bash
curl -LO https://f-droid.org/repo/com.tvlauncher_10603.apk
adb install com.tvlauncher_10603.apk
adb shell cmd package set-home-activity com.tvlauncher/.MainActivity
adb shell pm disable-user --user 0 com.google.android.tvlauncher   # opcional; reversible con pm enable
```

Al abrirlo por primera vez pide elegir las apps de la cuadrícula (máximo 14). La opción de accesibilidad que trae
(para capturar el botón Inicio) viene apagada y no hace falta.

## Otros ajustes que liberan RAM

| Ajuste | RAM liberada | Comando (reversible con `pm enable`) |
|---|---|---|
| Desactivar el servicio de recomendaciones de Google TV | ~19–26 MB | `pm disable-user --user 0 com.google.android.tvrecommendations` |
| Desactivar Launcher3 (launcher de respaldo sin uso) | ~33 MB | `pm disable-user --user 0 com.android.launcher3` |

No conviene desactivar el launcher de Google TV **sin** tener otro instalado: la única alternativa que queda es la
pantalla de emergencia de Ajustes (`FallbackHome`), que está vacía.

## Diagnóstico del control remoto

Si el control "a veces no responde", conviene separar hardware y software. El receptor es infrarrojo
(`meson-remote`, protocolo NEC, mapa `0xfe01`).

```bash
adb shell su -c 'echo 1 > /sys/class/remote/amremote/debug_enable'   # log del decodificador en dmesg
adb shell su -c 'getevent -lt /dev/input/event1'                     # pulsaciones que llegan a Android
# ... apretar cada flecha varias veces ...
adb shell su -c 'dmesg | grep meson-remote'
adb shell su -c 'echo 0 > /sys/class/remote/amremote/debug_enable'
```

Resultado en esta caja:

| Tecla | Código | Pulsaciones | Duración típica |
|---|---|---|---|
| Abajo | `0x1a` | 65 | 195 ms |
| Derecha | `0x51` | 49 | 196 ms |
| Izquierda | `0x50` | 48 | 192 ms |
| **Arriba** | `0x16` | 34 | **89 ms** |

- El decodificador no registró errores, y lo recibido coincide con lo que llegó a Android (35 señales de arriba,
  34 pulsaciones). Android no pierde nada.
- La tecla **arriba** manda señales cortadas, la mitad de largas que las demás, y a veces no llega nada. Es típico del
  **contacto de goma gastado** del botón más usado: se arregla limpiando con alcohol isopropílico o con pintura conductora.
  Otras opciones son la app Google TV del celular como control (la caja trae "Android TV Remote Service") o un control nuevo.
- La **lentitud general** era del launcher (FLauncher), no del control.
