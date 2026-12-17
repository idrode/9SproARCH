# Call audio / Audio de llamada

**EN.** On a modem call the ADSP carries the speech between the modem and the
codec. The kernel's voice session (`q6apm-voice`, already in linux-perpetua)
opens those graphs from a profile, `SM8650-NX769J-voice.bin`, made from the
phone's stock audio calibration. The profile holds factory calibration, so it
is **not** in this repository: make it from your own phone.

1. Copy `etc/acdbdata/pineapple_mtp/` from your stock `vendor` partition to a
   directory (`VAULT`).
2. Build `services/audio/voicegen` of
   [phonewave](https://github.com/denialwm/phonewave) with `make`. If it does
   not find `glib.h`, export `C_INCLUDE_PATH` and `CPLUS_INCLUDE_PATH` with the
   directories of `pkg-config --cflags-only-I glib-2.0`.
3. `VOICEGEN=.../voicegen ./nx769j-voiceprofile.py voice.toml SM8650-NX769J-voice.bin --vault VAULT`
   (with voicegen's libraries in `LD_LIBRARY_PATH`).
4. Install it in `/lib/firmware/qcom/sm8650/`, the files of `rootfs/ucm2/`, and
   reboot. callaudiod switches to the "Voice Call" mode by itself.

If the card does not come up, delete the profile and reboot. Known limits: no
echo cancellation or noise suppression (the stock module is not served to the
ADSP); without VoLTE the call goes over 3G / 2G; the speaker button is untested.

**ES.** En una llamada, el ADSP lleva la voz entre el módem y el códec. La
sesión de voz del kernel (`q6apm-voice`, ya en linux-perpetua) abre esos grafos
con un perfil, `SM8650-NX769J-voice.bin`, hecho con la calibración de audio de
fábrica. Por eso **no** está en este repositorio: genéralo con tu propio
teléfono, con los pasos de arriba. Si la tarjeta de sonido no aparece, borra el
perfil y reinicia. Límites: sin cancelación de eco ni de ruido; sin VoLTE la
llamada va por 3G / 2G; el botón de altavoz está sin probar.

`voice.toml` and the method come from Denial's Phonewave (MIT) / `voice.toml` y
el método vienen de Phonewave, de Denial (MIT).
