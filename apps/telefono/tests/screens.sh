#!/bin/bash
# Pictures of every screen with made up data, in a headless cage on the phone:
#   screens.sh OUT_DIR phone|messages|wide
OUT=$1; WHAT=$2; HERE=$(cd "$(dirname "$0")" && pwd)
if [ -z "$INSIDE" ]; then
	R=$(mktemp -d); chmod 700 "$R"; mkdir -p "$OUT"
	INSIDE=1 XDG_RUNTIME_DIR=$R WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 timeout 55 cage -- bash "$0" "$@"
	rm -rf "$R"; exit
fi
export QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY QT_QPA_PLATFORM=wayland QT_WAYLAND_DISABLE_WINDOWDECORATION=1
M=1116x2480; [ "$WHAT" = wide ] && { M=2480x1116; export W=1240 H=558; }
wlr-randr --output HEADLESS-1 --custom-mode $M --scale 2
. "$HERE/env.sh"
python3 "$HERE/sample.py"
shot() { sleep "${2:-0.5}"; grim -s 1 "$OUT/$WHAT-$1.png"; }
click() { "$HERE/click" "$@"; }
if [ "$WHAT" = messages ]; then
	"$BIN" --mensajes 2>"$OUT/$WHAT.log" & P="$P $!"
	shot 1-lista 2.5
	click 250 183; shot 2-remitente 0.8
	"$BIN" --mensajes sms:+34600111222; shot 3-chat 0.8
	"$BIN" --mensajes "sms:600111222?body=Llego%20en%20diez%20minutos"; shot 4-borrador 0.8
	click 519 1199; shot 5-enviado 1.4
	fake sms "+34600111222|Vale, te espero dentro"; shot 6-recibido
	click 80 1090 1000; shot 7-menu
	click 32 38; sleep 0.4; click 500 1166; shot 8-nuevo 0.7
	get messages 600111222 | grep -o 'diez minutos[^}]*' >"$OUT/$WHAT.txt"
else
	"$BIN" 2>"$OUT/$WHAT.log" & P="$P $!"
	shot 1-recientes 2.5
	if [ "$WHAT" = wide ]; then
		"$BIN" --tab=1; shot 2-teclado; "$BIN" tel:600111222; fake ring 612345678; shot 3-entrante; tel answer; shot 4-hablando
		tel hangup; exit
	fi
	click 200 285; shot 2-abierta
	"$BIN" --tab=2; sleep 0.4; click 200 185; shot 3-contactos
	"$BIN" --tab=1; sleep 0.3
	click 279 656; click 405 762; click 279 656; shot 4-teclado	# 262 = Ana
	click 250 440; click 279 1080; shot 5-llamando 1
	fake theyanswer; sleep 1.3; click 155 938; click 403 938; shot 6-hablando 0.8
	click 279 938; sleep 0.4; click 279 658; shot 7-tonos
	fake wait +34611222333; shot 8-segunda 0.6
	tel hangup; tel hangup; shot 9-fin 0.8
	fake ring +33612345678; shot 10-entrante 0.7
	click 175 1078; shot 11-rechazada 0.8
	grep -E "Dtmf|CreateCall|Hangup" "$T/fake" >"$OUT/$WHAT.txt"
fi
