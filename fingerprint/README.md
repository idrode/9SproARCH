# Huella nativa (Goodix gf96xx bajo pantalla)

> **Estado (23-dic-2026): FUNCIONA.** Registro, reconocimiento, servicio y pantalla de bloqueo
> (`rust/nx769j-fingerd`, `rust/nx769j-greeter`). Hecho y probado en un solo teléfono y con pocos dedos.
> Lo que sigue es el diario del trabajo, con pistas que luego resultaron falsas: lo válido está en las
> secciones del 23-dic, al final. / **Status: WORKING** — enroll, match, service and lock screen; tested on
> one phone. Below is the work log; the 2026-12-23 sections at the end are what holds.

Objetivo: desbloqueo por huella nativo en Linux, sin el contenedor Android. Sensor óptico
Goodix gf96xx (chip G7, imagen 154x154) cuya lógica vive en una TA (`goodixfp`) dentro de QTEE.
Plan: cargar la TA desde Linux → reproducir el protocolo HAL↔TA → demonio Rust con la API D-Bus
de fprintd (pam_fprintd, nx769j-greeter) → el compositor ilumina el sensor durante el escaneo.

Notas detalladas de ingeniería inversa: [NOTES.md](NOTES.md) (cadena Android, transporte,
tabla de comandos). Tablas: `re/cmds.txt` (comandos con su función HAL y tamaño),
`re/errors.txt` (códigos de error de la TA).

## Qué hay en el repo y qué no

En el repo: herramientas (`tools/`), notas, el parche para qtee_supplicant (`patches/`).

**NO** en el repo (propietario / personal; se queda en `~/fp-re` del móvil): extracción de
`vendor`, `odm`, `firmware_mnt` (modem_a, la TA), `persist` (calibración de fábrica de ESTE
sensor), `goodixfp.mbn`, los desensamblados `re/*.dis`, los clones de `src/` y el `prefix/`
compilado. Se regeneran con `tools/extract-vendor.sh`, `tools/extract-modem-persist.sh`
(en el móvil, solo lectura de las particiones) y `tools/squash.py`.

En el móvil, `~/fp-re/tools`, `~/fp-re/NOTES.md` y `~/fp-re/re/{cmds,errors}.txt` son enlaces
simbólicos a este directorio, así que lo que se edita y se commitea es lo mismo que se ejecuta.

## Montaje (en el móvil, aarch64)

```sh
mkdir -p ~/fp-re/src && cd ~/fp-re/src
git clone https://github.com/quic/quic-teec        # probado en 736419e
git clone https://github.com/quic/minkipc          # probado en a99e537
git clone https://github.com/quic/mink-idl-compiler   # idlc nativo (cargo), 4686c97
# libqcomtee
cmake -S quic-teec -B quic-teec/build && cmake --build quic-teec/build
# qtee_supplicant con gpfs parcheado (la TA usa los cmds gp legacy 0..3 con ruta absoluta)
git -C minkipc apply ~/src/9SproARCH/fingerprint/patches/minkipc-gpfs-legacy-gp-cmds.patch
# compilar minkipc con el idlc nativo e instalar en ~/fp-re/prefix (bin/qtee_supplicant, lib/)

# gfctl y fpload (necesita libcbor del sistema)
cd ~/fp-re/src/quic-teec
for p in gfctl fpload; do
  cc -O2 -o ~/fp-re/tools/$p ~/fp-re/tools/$p.c tests/common.c -Itests -Ilibqcomtee/include \
     build/libqcomtee/libqcomtee.a -lcbor -lpthread
done
```

Probar: `sudo ~/fp-re/tools/fp-test.sh [capture|enroll|auth]` (monta `/var/lib/nx769j-fp`,
enlaza `/mnt/vendor/persist` y `/data/vendor/goodix`, arranca qtee_supplicant, dibuja el
círculo, ejecuta gfctl). Logs: `~/fp-re/gfctl.log`, `~/fp-re/supplicant.log`.
`GF_TALOG=4` imprime el log de la TA (líneas `TA|`).

## Estado (2026-12-14)

Funciona:
- Cargar la TA desde Linux por `/dev/tee0` (qcomtee mainline), compat app loader UID 122.
  Sin parche de kernel.
- qtee_supplicant (minkipc) sirve los listeners fs (0xa) y gpfs (0x7000): la TA lee la
  calibración ella sola.
- keymaster64 está dentro de QTEE: `lookupTA` + cmd 0x205 da la clave HMAC envuelta → Goodix
  1000/10 OK.
- Init completo sin errores: wakeup, detector init, detectSensor, sensorInit (Delmar 0x290),
  algoInit, setActiveGroup, initFinish, authenticate.
- captureImage 1002/3 + readImage 1002/101 funcionan.
- Dedo abajo: viene de la pantalla táctil, no de la IRQ del sensor. gfctl lee
  `/dev/input/event2` (MT B, coords = 16x píxeles del panel), con EVIOCGRAB. Centro del sensor
  (558,1858) r=94 px de panel; círculo en `tools/fp-circle/shell.qml`.
- Enroll sin Gatekeeper: el archivo `persist/goodix/enable_test` (modo test de fábrica) hace
  que `gf_fpcore_enroll` se salte `validate_auth_token`. enrollImage 1001/1 = 0xb8
  (valid_sensor_ids u64 @0x30; respuesta +0x2c quedan pulsaciones (empieza en 20), +0x24
  finger_id). authImage 1001/2 = 0xb8 (ids @0x90; 0 = coincide, 1008 = no coincide).

Bloqueo actual — calidad de imagen:
- img_quality ~12-34 (bueno = 60-90). El "antipeeping" de la TA salta en cada frame, baja la
  calidad por debajo del umbral 21 y rechaza muestras (1014 IMAGER_DIRTY); quedan 19 para
  siempre. Un círculo más grande/brillante lo empeora (luz que entra por los bordes).
- Causa: falta HBM. `ro.vendor.feature.zte_fingerprint_global_hbm=true` → Android ilumina
  todo el panel en HBM global.
- Arreglo (commit 04120ea): `kernel/patches/0002` (panel rm692h0) añade el sysfs de solo
  escritura `fp_hbm`: `echo 1 > /sys/class/backlight/ae94000.dsi.0/device/fp_hbm` = DCS 0x51
  0xfff; `echo 0` restaura. gfctl ya lo usa (y si no existe, brillo máximo normal).
  **Falta compilar el kernel en el portátil y flashear**; después repetir
  `sudo ~/fp-re/tools/fp-test.sh enroll` y ver si `img_quality` supera 21.
- Si HBM no basta: el antipeeping es configurable (claves de gf_sensors.conf que el HAL envía a
  la TA con gf_sensor_set_config / delmar_set_sampling_cfg; gfctl no envía config → valores por
  defecto), o pasar un valor de sensor de luz realista a la captura (+0x54).

### Actualización 2026-12-14 (tarde): posición del sensor y estado del enroll

- Kernel con `fp_hbm` flasheado (boot_b) y probado: el nodo existe y `gfctl` lo activa. **El HBM por sí solo
  casi no cambia la calidad** (13-22 con el disco en la posición del icono de Android).
- **Causa real de la mala calidad: la posición del disco.** El icono de Android dice (558,1858) r=94
  (`ro.vendor.feature.fingerprint_sensorui_position_center_*`), pero dibujando el disco ahí `img_quality`
  sale 13-22; con el disco en **(625,1915)** sale 36-56. Tendencia medida (x del centroide del toque →
  calidad): 558→~15, 596→21, 625→28-34, 665→37-49, 699→55. Valores por defecto de `gfctl` y del
  `fp-circle/shell.qml` cambiados a (625,1915); se pueden sobreescribir con `GF_SENSOR_CX/CY`.
  Aún no está afinado (puede estar más a la derecha, ~700): probar 650/700.
- El toque (centroide) cae 40-90 px a la derecha del centro del disco aunque el dedo lo cubra; por eso la
  puerta `in_sensor` es de 200 px (`SENSOR_GATE_R`), no 94.
- `fp-test.sh`: el disco solo aparece cuando `gfctl` ya espera el dedo (`/run/gf-ready`); ventana de 60 s.
- **Pendiente: el enroll no avanza.** Tras la primera muestra buena `remaining` se queda en 19; la TA
  imprime `increase_rate=100, overlay=0` en cada muestra (no encuentra solape con la plantilla). Con las
  imágenes malas salía `overlay=97, increase_rate=0`. Ideas: afinar la posición, `major` bajo (toque ligero)
  da `1014`, mover un poco el dedo entre pulsaciones, revisar `gf_sensors.conf` / config del sensor.
- Resultados de la tarde (todas con `enable_test`): disco en (558,1858) → calidad 13-22; en (625,1915) →
  36-62 (la mejor serie: 55, 59, 62, 60, moviendo el dedo 2-3 mm entre pulsaciones); en (690,1915) → todo
  `1014`. Con calidad buena **`remaining_press_count` sigue en 19 y `do_duplicate_area_check` da
  `increase_rate=100, overlay=0` siempre**, también moviendo el dedo: no es la colocación. Cada muestra
  se toma como plantilla nueva (`template_num=2`). La petición `enrollImage` del HAL
  (`DelmarAlgo::normalEnrollImage`) rellena además `+0x38` (byte, miembro del contexto) y `+0x48`
  (`getDisableStudyPropertyFlag()`); `gfctl` los deja a 0 (probablemente iguales al HAL, sin probar).
  Sospechosos que quedan: configuración de muestreo (`gf_sensors.conf` / `setSamplingConfig`), el modo
  `enable_test` cambiando el algoritmo de enroll, o falta algo entre llamadas `enrollImage`.
- **Enroll avanza (2026-12-14, noche).** Causa del contador atascado: `gfctl` hacía `memset` de la petición
  `enrollImage` en cada pulsación, pero el HAL la conserva (estructura de entrada/salida: etapa `io_enr_stage`
  @0xac, restantes @0x2c, `finger_id` @0x24; además `+0x38`=first-sensor=1). Arreglado: se pone a cero solo
  en la primera. (**Corregido el 2026-12-16: el HAL NO la conserva**, ver la última sección.) Ahora `remaining` baja (19→13 en una pasada de ~20 pulsaciones, `overlay` ya no es siempre 0).
  La etapa alterna 1/0 y el contador solo baja en las de etapa 1: hacen falta ~40 pulsaciones para llegar a 0.
- Los `1014` restantes eran tomar la foto en el primer contacto (`major` 1-6). `gfctl` ahora espera a que
  el contacto se asiente (`SETTLE_MAJOR` 12, máx. 700 ms): casi todas las muestras dan calidad 38-67.
- Pendiente: completar 20/20 en una pasada, `saveTemplates`, probar `auth` (¿distingue dedos con `enable_test`?),
  demonio tipo fprintd + PAM/greeter. Seguir sin subir a GitHub.
- **Guardado de plantillas (2026-12-14, noche): aún no.** `saveTemplates` da 1049 `FINGER_NOT_EXIST`
  ("Finger info is not found") aunque se le pasen group/finger_id correctos (@0x20/@0x24 de la petición,
  salen de la respuesta de `enrollImage`), se envíe `enrollEnd` 1001/29 tras cada pulsación como hace el HAL
  (0x2c: gid @0x20, fid @0x24, temperatura u16 @0x28 = `Sensor::detectTemperature`, restantes u16 @0x2a) y
  se mande uno final con `remaining=0` antes de `postEnroll`. Con un enroll cortado (`GF_ENROLL_STOP_AT`)
  el dedo no se da de alta en la TA; falta comprobarlo con un enroll completo (restantes=0).
- **Último paso del contador:** con la yema bien puesta llega a `remaining=1` en ~55 pulsaciones; las dos
  últimas piden área nueva (`increase_rate>0`), y las pulsaciones parciales dan `1014`
  (`cali_process_img2mats: maybe a logo template, do not enroll`). Con el cristal sucio los `1014` aparecen
  antes (limpiar cristal y dedo ayuda). Pendiente entender esa condición.
- `fp-test.sh` bloquea el reposo con `systemd-inhibit` (la cadena de inactividad bloqueaba el móvil a mitad).

Siguiente: enroll completo de 20 pulsaciones + saveTemplates 1000/9, auth y comprobar que
distingue dedos (que el modo test no apruebe siempre), luego demonio Rust tipo fprintd + PAM.

### Actualización 2026-12-14 (noche): el enroll se atasca en "Queda 1"

- Con el estado de la estructura persistente, `enrollEnd` y espera de contacto, el enroll llega a `remaining_press_count=0`
  interno (20 de 21 plantillas), pero la respuesta de `enrollImage` se queda en `samples_remaining=1` para siempre
  (probado 160 pulsaciones, varios dedos/zonas, disco r=47 y r=70). Todas las pulsaciones extra salen con
  `increase_rate=0, overlay=100` o `1014` ("maybe a logo template").
- En la TA (`goodixfp.mbn`, rizin; cuidado: `objdump -b binary` da direcciones = vaddr + 0x1000): la respuesta es
  `max(0, objetivo - [finger_ctx+28])` (fn en 0x62c11b..0x62d4xx vaddr), distinta del `remaining_press_count` del log.
  Solo cuentan las pulsaciones que pasan por `OPN_fake_detect` (las de zona nueva, `enroll flag = 1`).
- `saveTemplates` da 1049 porque `gf_fingerlist_find_finger_by_id` no encuentra el dedo: la TA solo lo añade a su lista
  al llegar la respuesta a 0. Nada configurable por el HAL (el algoritmo trae su config dentro de la TA; `gf_sensors.conf`
  es de captura).
- Ideas pendientes: qué escribe `[finger_ctx+28]` (compactación `0x222740`/`0x6239e4` al pasar de objetivo/2), el
  global "enroll flag" (0xd141f8), calidad de imagen (40-57 vs 60-90 del Android), posible diferencia con el HAL en la
  secuencia entre pulsaciones.

### Actualización 2026-12-15: coordenadas del toque, 1001/24 y estado del atasco final

- **Causa del contador atascado en 19 (resuelta):** `gfctl` no mandaba la posición del dedo. El HAL copia la
  información del toque en la petición `readImage` (1002/101, 0x58 B): x @+0x2c, y @+0x30 (struct
  `gf_delmar_coordinate_info_t`), major @+0x44, minor @+0x48, orientación @+0x4c. Con ceros la TA veía todas las
  pulsaciones en el mismo sitio (`press_x=0`, `overlay=100`, `increase_rate=0`). `gfctl` rellena x/y relativos al
  centro del disco (`GF_COORD=1` por defecto, `GF_COORD_BX/BY` = sesgo del centroide, ~55 en x; `GF_COORD=2` absolutas,
  `0` desactiva). Con eso `remaining` baja con normalidad.
- **1001/24 (`DelmarFingerprintCore::onAfterEnrollAlgo`)**: el HAL lo manda tras cada `enrollImage` (gid @0x20, fid @0x24,
  u16 @0x28), además del `enrollEnd` 1001/29. `gfctl` lo manda (`GF_EE24=0` lo desactiva). Con él `remaining=1` se alcanza en
  ~40 pulsaciones en vez de ~58. `enumerate` (1000/7) también se llama (`GF_ENUM=0` lo desactiva) pero no cambia nada.
- **Atasco final (sin resolver):** al llegar a `template_num=21, remaining_press_count=0` la TA llama a
  `fingerFeatureRegister` (librería de algoritmo, ofuscada; "CheckRegist") y falla en cada pulsación
  (`fingerFeatureRegister err`, resultado 1014). La respuesta se queda en `samples_remaining=1` y `saveTemplates`
  da 1049 porque el dedo no llega a la lista de la TA. `GF_ENROLL_STOP_AT=1` (guardar al llegar a 1) tampoco sirve.
  `Fingerlist is null` es inocuo (lista vacía; sale desde la primera pulsación).
- **Rechazo `1014` "maybe a logo template"**: sale cuando la rutina de calibración `0x62538c` devuelve 0x7538 (30008);
  no depende de la distancia al centro ni del `major` (medido en 89 muestras).
- **Hipótesis principal:** el registro final falla por calidad de imagen (`img_quality` 39-57 frente a 60-90 en Android).
  Siguiente: comparar con lo que el HAL manda a la TA y `gfctl` no (exposición 1002/105 `setExposureTime`, valor del sensor de
  luz en la captura, configuración de muestreo / `gf_sensors.conf`).
- Sin resolver y sin probar: volcado de imágenes por `HalDump::getDumpData` (petición 0x64104 B) para ver las imágenes
  aceptadas y rechazadas.

### Actualización 2026-12-16: la secuencia exacta del HAL (compilado, **sin probar con el dedo**)

Leído en `libgf_hal.so` (`FingerprintCore::onEnrollDownEvt` y las versiones Delmar de cada paso). Por cada pulsación:

1. `createEnrollCmd()`: la petición de `enrollImage` (0xb8 B) es **nueva y a cero en cada pulsación**; u16 @0x2c = u32 @8
   de la configuración que devuelve `sensorInit` (1002/2, en +0x20).
2. `onEnrollStart`: 1001/22 (ids a cero), `wakeupSensor` 1002/9, y `startAEC` 1002/107 solo si config[456] > 0.
3. Captura 1002/3: `+0x44`=1, `+0x4c` = número de pulsación (desde 1), `+0x3c` = bit 1 de config[172]. Lectura 1002/101.
4. `enrollImage` 1001/1.
5. **1001/24 solo si la respuesta lo pide** (byte @0x88 >= 1) y desde la 2.ª pulsación, con las restantes en u16 @0x28.
   Si sale bien, el registro termina (restantes = 0). `gfctl` lo mandaba siempre y con 0.
6. Con restantes = 0: `saveTemplates` 1000/9 **al momento**, antes de `cancel` / `postEnroll`.
7. Si no, y `io_enr_stage` (@0xac) != 0: **segunda llamada a `enrollImage` con la misma petición y la misma imagen**,
   sin capturar otra vez. Después `enrollEnd` 1001/29 y `sleepSensor` 1002/8.

- **Lo que estaba mal:** `gfctl` guardaba la petición entre pulsaciones y no hacía la segunda llamada: la segunda mitad
  de cada muestra se calculaba con la imagen de la pulsación siguiente. Encaja con el registro del 15-dic (la etapa alterna
  1/0 y solo baja cada dos pulsaciones). **Que esto cause el `fingerFeatureRegister err` final es una hipótesis.**
- Las coordenadas: en la ruta normal de ZTE (`dealFingerPressDown`) salen de `gf_sensors.conf`, que no se ha encontrado en
  el móvil, es decir ceros (`GF_COORD=0`). Las reales solo van por la ruta de depuración. Hay que probar las dos.
- `gfctl` sigue ahora esa secuencia. Variables: `GF_COORD` 0/1/2, `GF_AEC` 0/1 (sin ella, lo que diga la configuración),
  `GF_SLEEP=0` (no dormir / despertar el sensor), `GF_TEMP` (30), `GF_LOG`. Ya no existen `GF_EE24` ni `GF_ENROLL_STOP_AT`.
  `fp-test.sh`: `GFCTL=` para usar otro binario.
- Qué mirar en el registro: la línea `config:` (valores que antes no se leían), `first call` / `second call`, y si al
  final sale `ENROLLED OK` o sigue `fingerFeatureRegister err`.

### Plan B (2026-12-16): exposición y volcado de lo que ve el sensor (compilado, **sin probar**)

Solo si la secuencia del HAL no basta. Leído de `libgf_hal.so`, en `tools/gfctl.c`, apagado si no se pide:

- **Exposición.** `1002/106` la lee y `1002/105` la cambia (0x40 bytes: `float` en +0x20, `u8` en +0x3c).
  El HAL rechaza menos de 0,5. No se sabe la unidad: por eso `GF_EXPO=x1.5` multiplica el valor actual
  (`GF_EXPO=<número>` lo fija). La autoexposición (`GF_AEC`) puede volver a cambiarla.
- **Volcado.** `1004/0` (0x64104 bytes): +0x24 = primer trozo, +0x28 = qué (0 dispositivo, 1 registro,
  2 autenticación), +0x2c = byte al azar. Respuesta: datos desde +0x2c (hasta 0x64000), longitud en +0x6402c,
  total en +0x64030, «quedan más» en +0x64034; cada par de bytes viene intercambiado y con XOR de ese byte.
  `GF_DUMP=<carpeta>` guarda un fichero por pulsación. **Puede contener imágenes de la huella**: carpeta en RAM,
  borrarla al acabar y no sacarla del teléfono. No se sabe si la TA lo entrega cifrado.
- En el móvil: `sudo bash ~/fp-re/planb/huella2.sh e|f|g` (más exposición, menos, volcado a `/run/gf-dump`).

### Actualización 2026-12-23: **reconoce el dedo**

- **La causa del «no match» era la posición de la luz.** Con un papel blanco sobre el cristal y un punto de luz
  móvil (`huella.sh papel`, modo `scan` de `gfctl`), el sensor recibe el máximo en **(558,1858)**, el centro que da
  ZTE. Señal sobre el negro (~394): 1609 con el disco ahí, 684-793 con el disco en (625,1915), que se usaba desde el
  14-dic. La TA dice que el sensor mide 84x82 px: aquel disco tapaba solo la mitad. **La `img_quality` mayor de
  entonces era engañosa** (corrige lo dicho arriba sobre (625,1915)).
- La luz de ZTE (app `FingerprintSensorUi_ZTE`): círculo #ffffff de ~92 px de radio y máscara negra en el resto de la
  pantalla. `fp-circle/shell.qml` hace ahora lo mismo.
- Resultado, con `GF_COORD=0` y la exposición sin tocar: registro 21/21 capturas; dedo registrado **4 de 5**
  (puntuaciones 46-85); otro dedo **0 de 5** (máximo 0). Son pocas pulsaciones: falta probar más.
- Pendiente: calidad (13-45) y brillo (~1250 de 1559).

### Servicio (2026-12-23)

`rust/nx769j-fingerd`: servicio `nx769j-fingerd` (carga la TA una vez, ~1,3 s, y la deja lista con el sensor dormido;
protocolo de líneas en `/run/nx769j-fp/sock`, descrito en `src/main.rs`) y orden `nx769j-fp`
(`enroll`, `verify`, `list`, `delete ID`, `status`, `reset`). Quien pide una lectura dibuja la luz.
Registrar pide la contraseña si no se es root; 5 fallos seguidos bloquean hasta `reset`. `enable_test` solo existe
durante el registro.

- Compilar: `QCOMTEE_LIB_DIR=<carpeta con libqcomtee.a> cargo build --release -p nx769j-fingerd`.
- Instalar: los dos binarios en `/usr/local/bin`, `fp-circle/shell.qml` como `/usr/local/share/nx769j-fp/light.qml`,
  `qtee_supplicant` y `libminkadaptor.so*` en `/usr/local/lib/nx769j-fp`, `goodixfp.mbn` en `/var/lib/nx769j-fp` (0600) y
  `rootfs/systemd/nx769j-{qtee-supplicant,fingerd}.service`. Los enlaces `/mnt/vendor/persist` y `/data/vendor/goodix`
  los crea `tools/fp-test.sh` (quedan en disco). Al final, `systemctl enable --now nx769j-fingerd`.
- Pantalla de bloqueo: `rust/nx769j-greeter/src/finger.rs`. Marca sobre el sensor con el teclado escondido; dibuja la
  luz y desbloquea. Tras 5 fallos, o con el PIN bloqueado, solo PIN o contraseña.
- La clave de keymaster solo se da con la TA ya cargada (antes: estado -16773124).
- `gfctl` y el servicio no pueden usarse a la vez: parar antes el servicio.
