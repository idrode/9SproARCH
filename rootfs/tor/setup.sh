#!/bin/sh
# Instala el botón de Tor (Firefox de Android y el DNS de Android por Tor) y lo
# prueba. Una vez, con sudo, con Droidloom en marcha. Lo deja apagado.
# Quitar: sudo sh setup.sh quitar   (el paquete tor se queda)
[ "$(id -u)" = 0 ] && [ -n "$SUDO_USER" ] || { echo "Con sudo, por favor."; exit 1; }
here=$(dirname "$(readlink -f "$0")")
S=nx769j-tor.service
BIN=/usr/local/bin/nx769j-tor
UNIT=/etc/systemd/system/$S
RULES=/etc/polkit-1/rules.d/50-nx769j-tor.rules

if [ "$1" = quitar ]; then
	systemctl stop $S
	rm -f $UNIT $RULES $BIN
	systemctl daemon-reload
	echo "Quitado."
	exit
fi

set -e
new=$here/../../rust/target/release/nx769j-tor
[ -x "$new" ] || { echo "Falta $new (cargo build --release -p nx769j-tor)"; exit 1; }
pacman -S --needed --noconfirm tor
systemctl stop $S 2>/dev/null || true
install -Dm755 "$new" $BIN
install -Dm644 "$here/../systemd/$S" $UNIT
sed "s/@USER@/$SUDO_USER/" "$here/50-nx769j-tor.rules" > $RULES
chmod 644 $RULES
systemctl daemon-reload
set +e

echo "Conectando con Tor (hasta 90 s)..."
systemctl start $S
n=0
while [ $n -lt 90 ]; do
	st=$(cat /run/nx769j-tor/state 2>/dev/null)
	case $st in on | error*) break ;; esac
	n=$((n + 1))
	sleep 1
done
echo "Estado: ${st:-ninguno}"
if [ "$st" = on ]; then $BIN check; ok=$?; else ok=1; fi
[ $ok = 0 ] || journalctl -u $S -n 25 --no-pager -o cat
systemctl stop $S
sleep 1
left=$(nft list tables 2>/dev/null | grep nx769j_tor)
[ -z "$left" ] || { echo "FALLO: quedan reglas: $left"; ok=1; }
if [ $ok = 0 ]; then
	echo "Listo. Queda apagado: enciéndelo con el botón."
else
	echo "Algo no va: queda apagado. Enséñame lo de arriba."
fi
exit $ok
