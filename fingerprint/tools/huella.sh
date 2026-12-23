#!/bin/bash
# Luz como Android: disco blanco r=94 en el centro oficial (558,1858) y el resto negro (23-dic).
# Uso: sudo bash huella.sh papel      (papel blanco sobre la parte baja: busca el sensor)
#      sudo bash huella.sh registrar  (aparta la plantilla actual y registra)
#      sudo bash huella.sh mio | otro (verificar)
D=$(dirname "$(readlink -f "$0")")   # gfctl y fp-test.sh al lado
O=/home/ander/fp-re/pos              # registros
T=/var/lib/nx769j-fp/goodix
case "${1:-}" in papel) M=scan ;; mio|otro) M=auth ;; registrar) M=enroll ;; *) sed -n '3,5p' "$0"; exit 1 ;; esac
[ "$(id -u)" = 0 ] || { echo "Hace falta sudo"; exit 1; }
if [ "$M" = enroll ] && ls "$T"/finger_* >/dev/null 2>&1; then
	B=/var/lib/nx769j-fp/goodix-antes-$(date +%d%H%M%S)
	install -d -m 700 "$B" && mv "$T"/finger_* "$T"/auth_token_* "$B"/ || exit 1
	echo "Plantilla anterior apartada en $B"
fi
if [ "$M" = scan ]; then
	L="558,1858,94 625,1915,94 558,1858,2"
	for x in $(seq 408 30 768); do L="$L $x,1858,40 $x,1915,40"; done
	for y in $(seq 1708 30 2068); do L="$L 558,$y,40 640,$y,40"; done
	export GF_SCAN="$L 558,1858,94 625,1915,94 558,1858,2"
fi
mkdir -p "$O"
export GF_COORD=0 GF_SENSOR_CX=${GF_SENSOR_CX:-558} GF_SENSOR_CY=${GF_SENSOR_CY:-1858}
export FP_QML=$D/fp-circle/shell.qml GFCTL=$D/gfctl GF_LOG=$O/$1-$(date +%d-%H%M%S).log
bash $D/fp-test.sh $M | grep --line-buffered -E '^(==|--)'
echo; echo "Registro completo: $GF_LOG"
case $M in
enroll) grep -aE '^== (enroll (SAVED|NOT)|saveTemplates)' "$GF_LOG"
	echo "Solapan (>=90): $(grep -acE 'overlay=(9[0-9]|100)' "$GF_LOG") de $(grep -acE 'overlay=' "$GF_LOG")" ;;
auth) echo "Reconocidas: $(grep -acE '^== auth .*\(MATCH\)' "$GF_LOG") de $(grep -acE '^== auth [0-9]' "$GF_LOG")" ;;
esac
