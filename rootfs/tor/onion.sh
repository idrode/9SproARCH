#!/bin/sh
# Deja que el Firefox de Android abra direcciones .onion (user.js de su perfil:
# la versión normal no tiene about:config). Una vez, con sudo. Cierra Firefox.
# Deshacer: sudo sh onion.sh quitar
APP=${APP:-/var/lib/droidloom/users/1000/data/data/data/org.mozilla.firefox}
PREF=network.dns.blockDotOnion
[ -d "$APP" ] || { echo "No veo los datos de Firefox en $APP (¿con sudo?)"; exit 1; }
value=false; [ "$1" = quitar ] && value=true

found=0
for prefs in "$APP"/files/mozilla/*/prefs.js; do
	[ -f "$prefs" ] || continue
	js=$(dirname "$prefs")/user.js
	# "true" es lo de fábrica: se escribe porque Firefox guarda lo anterior
	{ [ -f "$js" ] && grep -v "\"$PREF\"" "$js"; echo "user_pref(\"$PREF\", $value);"; } > "$js.new"
	chown --reference="$prefs" "$js.new" && chmod --reference="$prefs" "$js.new" && mv "$js.new" "$js" || exit 1
	echo "Escrito: $js"
	found=1
done
[ $found = 1 ] || { echo "No encuentro el perfil de Firefox: ábrelo una vez y repite."; exit 1; }

uid=$(stat -c %u "$APP")
if [ "$uid" -ge 10000 ] && pkill -u "$uid"; then echo "Firefox cerrado."; fi
echo "Listo: abre Firefox otra vez."
