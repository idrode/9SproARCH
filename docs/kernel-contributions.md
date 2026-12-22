# Candidatos para aportar al kernel

Registro vivo de lo que podría enviarse a `linux-perpetua` (Denial) o, más adelante, al kernel mainline. Se
añade una fila cuando aparece un candidato y se actualiza el estado cuando cambia. Los parches están en
`kernel/patches/`; el árbol de trabajo es `archmobile/linux-perpetua`, rama `redmagic/9spro`.

La base del kernel es [linux-perpetua](https://github.com/denialwm/linux-perpetua) de Denial. Todo lo que
se tome de su árbol conserva su autoría (`git am` / `cherry-pick`) y se cita en el README y en el Change log.

## Antes de enviar cualquier cosa

- Cada commit lleva `Signed-off-by` con la identidad real de quien lo envía. Eso lo decide la persona, no el
  asistente: quitar o cambiar los `Co-Authored-By` de los parches antes de enviarlos.
- Nada de lo específico de este montaje: `panic=0`, `softlockup_panic`, `*_ignore_unused`, rutas propias.
- Pasar `scripts/checkpatch.pl --strict` y, si hay binding, `make dt_binding_check`.
- Para mainline: un parche por cambio, mensaje que explique el porqué, enviar por lista de correo con
  `get_maintainer.pl`. Para Perpetua: preguntar primero si prefieren PR o parches.
- Probar sobre la base **actual** de Perpetua, no sobre la de noviembre.

## Estados

`idea` → `por limpiar` → `listo` → `enviado` → `aceptado` / `rechazado`

## Candidatos

| # | Parche / tema | Tipo | Destino | Estado | Notas |
|---|---|---|---|---|---|
| 1 | Soporte del RedMagic 9S Pro (NX769J): `dt-bindings: arm: qcom`, DTS `sm8650-nubia-nx769j`, `devices/nx769j`, fragmento de config SM8650 | dispositivo | Perpetua | por limpiar | Quitar bootargs de debug. Ellos tienen `nx809j` (11 Pro) como modelo de estructura. Probado en hardware. |
| 2 | `drm/panel: Add Raydium RM692H0 DSC panel` + `dt-bindings` | driver | Perpetua, mainline | por limpiar | **Es el candidato más claro**: upstream solo tiene `rm692h5` y `rm692e5`, no el H0. Panel en modo comando con DSC. Pasar checkpatch y `dt_binding_check`. |
| 3 | `leds: rgb: Add a driver for the Awinic AW22127` + `dt-bindings` | driver | — | **ya existe en Perpetua** | Doctor Logix lo añadió el 2026-11-25 (`leds-aw22127.c`). Nuestro driver se descarta al subir la base. Quedan por comprobar los dos arreglos propios (frames de más de 8191 ms; frames negros en un grupo oscuro): si su driver tiene los mismos fallos, enviárselos como parches contra el suyo. |
| 4 | `Input: Add a driver for the Awinic AW9620x SAR sensor` + `dt-bindings` | driver | — | **ya existe en Perpetua** | `aw9620x-key.c` + `awinic,aw96205.yaml` (Doctor Logix, 2026-11-25). Mismo `compatible`; el binding de ellos acepta nuestras propiedades. Descartado el nuestro; solo cambia el símbolo de config (`INPUT_AW9620X_KEY`). |
| 5 | `drm/msm/mdss: Power-cycle the MDSS domain once at probe on SM8650` | fix | Perpetua, mainline | por limpiar | Perpetua ya lo hace para `eliza-mdss` y `sm8550-mdss`; falta `sm8650-mdss`. Corto y fácil de revisar. |
| 6 | `arm64: dts: qcom: sm8650-nubia-nx769j: Enable IPA` + firmware `ipa_fws` | DTS | Perpetua | por limpiar | El nodo `&ipa` está desactivado en `sm8650.dtsi`. Va con el DTS del dispositivo. |
| 7 | AMIC4 desde MIC BIAS4, captura por el DAI TX de SoundWire, tipo de interruptor de masa del jack | DTS | Perpetua | por limpiar | El driver AW88261 ya existe en Perpetua (`sound/soc/codecs/aw88261.c`); solo nuestros nodos del NX769J. Separar lo genérico de SM8650 de lo propio de la placa. |
| 8 | `fw_devlink.sync_state=timeout` y su diagnóstico (interconnect, gcc, gpucc pendientes por falta de consumidores) | investigación | Perpetua (issue) | idea | No es un parche: es la explicación de por qué el SoC no duerme (`cxsd` / `aosd` / `ddr` en 0). Útil aunque no se envíe código. |
| 9 | Apagado y reinicio en este móvil: intentos con `pshold-notifier` y por qué fallan | investigación | Perpetua (issue) | idea | `~/redmagic-record/pshold-notifier-attempt.diff`. Las escrituras en el camino final no surten efecto; la escritura desde el sistema en marcha sí. |
| 10 | WoWLAN despierta con cualquier paquete TCP (Tailscale) | investigación | Perpetua (issue) | idea | Falta una solución: patrones WoWLAN solo para las direcciones que importan. |

## Pendiente de investigar (podrían pasar a candidatos)

- `smp2p-sleepstate` para SM8650: nodo escrito y compilado (rama local `prueba-dec16`), sin arrancar. El driver ya está en Perpetua.
- Modo de los reguladores SMPS/BOB: nuestro DTS forzaba HPM en 9 fuentes; parche compilado, sin arrancar (solo nuestra placa).
- IPA: la suspensión espera sin límite al canal TX del módem; parche compilado, sin probar. Es candidato genérico si se confirma.
- Votos de sleep BCM / ISLAND1 en el interconnect de SM8650, como el commit de Kaanapali que los alinea con el stock.
- Quitar `clk_ignore_unused`, `pd_ignore_unused` y `regulator_ignore_unused` de uno en uno, ya que Perpetua no los usa en el 11 Pro. (16-dic: `regulator_ignore_unused` no cambiaría nada aquí: los raíles sin usuario salen con estado desconocido y `regulator_late_cleanup` los da por apagados. Leído en el código, sin probar.)

## Registro

- 2026-12-13 (2): al subir la base a `perpetua/v7.3` (0c4e7e76, 2026-12-12) se ve que upstream ya trae los drivers AW22127, AW9620x y AW88261: candidatos 3 y 4 descartados, 7 recortado. El 5 (MDSS) sigue siendo nuestro; upstream añadió SM8475 a la misma lista y se fusionó a mano.
- 2026-12-13: creado. Candidatos 1 a 10 sacados de los 31 parches de `kernel/patches/` y de lo medido en la sesión del consumo.
