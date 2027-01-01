# Pendiente (para seguir desde el portátil)

Escrito en el teléfono el 2027-01-01 a las 21:15. El detalle de cada día está en el registro de `CLAUDE.md`.

## 1. El teléfono se reinicia al despertar

**Qué pasó.** El 1 de enero a las 20:55 se reinició al desbloquearlo. La caja negra (`rootfs/caja`, instalada unos minutos antes) guardó por primera vez lo que pasa justo antes:

```
[888.198] PM: suspend entry (s2idle)
[888.923] qcom_q6v5_pas 4080000.remoteproc: fatal error received: lte_rrc_llc.c:7712:Assert 0 failed:
          DS_3GPP_BEARER_SWITCH_COMPLETE_IND not rcvd from DS in 2600ms
[889.934] remoteproc0: handling crash #1 in modem / recovering modem
[889.934] ipa 3f40000.ipa: received modem crashed event
[889.937] ipa 3f40000.ipa: unexpected tagged packet from endpoint 2
[889.937] PM: suspend exit
[892.331] ipa 3f40000.ipa: received modem offline event
[892.332] remoteproc0: stopped remote processor modem
[892.351] ipa 3f40000.ipa: received modem starting event
          (fin: no hay nada más)
```

**Lectura.** Son dos fallos seguidos:

1. El firmware del módem se cae durante el sueño o al despertar.
2. Linux intenta arrancarlo otra vez y el teléfono entero se reinicia en ese momento, en 1 s más o menos. Un módem caído no debería tirar el teléfono.

**Qué es seguro y qué no.** El registro es de un solo reinicio. Los 12 anteriores desde el 27 de diciembre se parecen (despierta y muere en segundos), pero de ellos no hay registro del kernel, así que no está probado que sean lo mismo. En este caso no fue el PCIe: el Wi-Fi volvió bien.

**Sospecha principal (sin probar).** El IPA, que lleva los datos entre el módem y Linux:

- `sm8650.dtsi` usa `"qcom,sm8650-ipa", "qcom,sm8550-ipa"`, y el driver solo conoce el segundo: coge `ipa_data_v5_5`.
- Esa tabla no tiene `modem_halt_channels`. Solo lo tiene `ipa_data_v5_5_kaanapali` (`GENMASK(8, 0)`), en `drivers/net/ipa/data/ipa_data-v5.5.c`.
- El commit 7e54e10685 explica para qué sirve: parar los canales del módem antes de arrancarlo otra vez, como hace el driver de Qualcomm desde IPA v4.0.
- Su compañero 04ceb136a9 (dar energía al IPA mientras el módem rearranca; sin él, el Kaanapali se colgaba) ya está en nuestro kernel.

**Pasos, en este orden:**

1. Reproducirlo sin esperar a que pase. Guardarlo todo antes, porque puede reiniciar el teléfono. Con root y debugfs montado: `echo 1 > /sys/kernel/debug/remoteproc/remoteproc0/crash`, con `dmesg -w` por ssh. Si se reinicia, el fallo 2 queda confirmado y se puede probar cada arreglo en minutos.
2. Repetirlo con los datos móviles apagados, para ver si depende del IPA.
3. Parche: añadir una entrada propia `qcom,sm8650-ipa` con `modem_halt_channels`. La máscara hay que sacarla de los canales del módem en el driver de fábrica del SM8650; no copiar la del Kaanapali sin mirarlo.
4. Si sigue igual, mirar el rearranque en `qcom_q6v5_pas.c` (`qcom_pas_start`, memorias DSM, `q6_mpss_dtb`).
5. Después, buscar por qué se cae el módem (fallo 1).

**Parche temporal posible, sin recompilar (sin probar):** `echo disabled | sudo tee /sys/class/remoteproc/remoteproc0/recovery`. Si el módem se cae, Linux no lo rearranca y el teléfono debería seguir encendido, pero sin llamadas, SMS ni datos hasta reiniciar.

**Tras otro reinicio:** `nx769j-caja last` y `nx769j-rastro last`. Buscar `fatal error received`.

## 2. Que duerma de verdad: el OnePlus 12R lo consigue

- **El nuestro:** CX y DDR sí se apagan, pero XO nunca (`aosd` = 0 en `/sys/kernel/debug/qcom_stats`). Gasta unos 190-220 mA dormido.
- **Ejemplo que funciona:** OnePlus 12R (SM8550, el mismo chip Wi-Fi), commit [310c92f882](https://github.com/denialwm/linux-perpetua/commit/310c92f882a743cda1aa2a0d9bb69f4b43fb49a5), "enable s2idle and full SoC power collapse": apaga CX, DDR y XO. Es para SM8550, no se puede aplicar tal cual. Qué cambia, para hacer la versión SM8650:
  - `drivers/interconnect/qcom/sm8550.c`: BCM MC4 y SH5, sin keepalive en QUP0..2, y ACV se mantiene (lo nuestro: `sm8650.c`).
  - `drivers/soc/qcom/llcc-qcom.c`: ISLAND1 e ISLAND4 como `res_ways`.
  - `drivers/clk/qcom/gcc-sm8550.c`: `PWRSTS_RET_ON` en los GDSC del USB.
  - `pinctrl-sm8550-lpass-lpi` y `lpass-wsa-macro`: PM en el sueño del sistema.
  - Device tree: `smp2p-sleepstate` del ADSP, IRQ de despertar y pinctrl de UART14, PDC del WCN7850, modos LPM de los reguladores.
  - Config: `CONFIG_QCOM_SMP2P_SLEEPSTATE`, `mem_sleep_default=s2idle`.
- **Otro ejemplo reciente:** [PR #441](https://github.com/denialwm/linux-perpetua/pull/441), ASUS ai2202, mismo objetivo (abierto el 1 de enero).
- **Base:** pasar a `perpetua/v7.4`. Ya trae el arreglo del PCIe (nuestro 0036) y el de RPMh (e26380a87d, esperas sin límite). Añadir `CONFIG_PM_DEBUG=y`.
- **Sin arrancar todavía:** parches 0034 (reguladores), 0035 (enlace Wi-Fi durante el sueño) y 0036.
- **Cómo medir:** `aosd`, `cxsd` y `ddr` en `qcom_stats` antes y después de 10 min bloqueado, y mA en `/var/log/nx769j-sleep.log`.

El arreglo del 12R es para el consumo. No hay nada que diga que cure el reinicio del punto 1.

## 3. Nuestro microG (`rust/nx769j-push`)

**Hecho:** un solo canal push de Google (`mtalk.google.com:5228`, sin cuenta) para las apps nativas. D-Bus `org.nx769j.Push`: `Register(app, clave)` y señal `Push(app)`. `nx769j-push --test` se envía un push a sí mismo: llega en 110-250 ms. El estado, con secretos, está en `~/.local/state/nx769j-push` y no se sube.

**WhatsApp por push web: no funciona.** Aceptó el registro, pero 4 mensajes reales con Wasap cerrado no dieron ningún push en 1 min, tampoco vinculado como Chrome. Alargar los keepalives tampoco sirve: el servidor pregunta cada 45 s más o menos.

**Hecho en su lugar:** siestas cortas. Wasap conserva la conexión y el teléfono vuelve a dormir enseguida (`nap.rs`, `nx769j-autosleep`). Instalado a las 19:12, consumo sin medir; estimado 150-160 mA frente a 220.

**Falta decidir para quitar esos despertares:**

- **A, timbre en el Umbrel:** otro dispositivo vinculado allí, que solo manda un push a `nx769j-push` cuando llega un mensaje. Usa piezas ya probadas. Falta saber la arquitectura del Umbrel.
- **B, registrar Wasap como Android con FCM:** sin servidor, pero se hace pasar por la app oficial y puede costar la cuenta. Solo con un sí claro.

**Después, Telegram:** `account.registerDevice` acepta push web (tipo 10). El cliente instalado es Tilegram: necesita compilación propia o un ayudante.

**En el portátil:** la parte de Wasap está en la rama `push` del repo privado `wasap`, que tiene que estar al lado de este (`../9SproARCH`), porque usa archivos de `apps/contactos`.

## 4. Sin comprobar en el teléfono

- Siestas cortas: una hora bloqueado sin cable, comparar con 220 mA y ver si llegan los WhatsApp.
- Temas de hoy (`negro`, `neo`, `noctara`): probar con el dedo y con la pantalla en horizontal.
- `nx769j-greeter`: el cambio de la isla al desbloquear necesita `sudo sh ~/bloqueo.sh`.
