# Sourced by the tests: two private buses, a home of its own, the pretend
# phone and the service. Nothing here can reach the real modem or history.
T=$(mktemp -d); HERE=$(cd "$(dirname "$0")" && pwd); BIN=${BIN:-$HERE/../target/release/nx769j-telefono}
mkdir -p "$T/bin" "$T/home" "$T/run"; chmod 700 "$T/run"
sed 's|<standard_session_servicedirs />||' /usr/share/dbus-1/session.conf >"$T/bus.conf"
for c in hyprctl qs pw-play systemd-inhibit systemd-run xdg-open; do printf '#!/bin/sh\necho "%s $*" >>%s/ran\n' $c "$T" >"$T/bin/$c"; done
printf '#!/bin/sh\necho "amixer $*" >>%s/ran\ncase "$*" in *cset*) for v; do :; done; echo "$v" >%s/mic;; esac\necho "  : values=$(cat %s/mic 2>/dev/null || echo 84)"\n' "$T" "$T" "$T" >"$T/bin/amixer"
chmod +x "$T"/bin/*
export PATH="$T/bin:$PATH" HOME="$T/home" XDG_RUNTIME_DIR="$T/run" NX769J_TELEFONO_DIR="$T/home/db"
export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$T/sys" DBUS_SESSION_BUS_ADDRESS="unix:path=$T/ses"
P=
dbus-daemon --config-file="$T/bus.conf" --address="$DBUS_SYSTEM_BUS_ADDRESS" --nofork 2>/dev/null & P="$P $!"
dbus-daemon --config-file="$T/bus.conf" --address="$DBUS_SESSION_BUS_ADDRESS" --nofork 2>/dev/null & P="$P $!"
trap 'kill $P 2>/dev/null; wait 2>/dev/null; rm -rf "$T"' EXIT
sleep 0.4
python3 "$HERE/fake_phone.py" >"$T/fake" 2>&1 & P="$P $!"
sleep 0.6
"$BIN" --daemon 2>"$T/log" & P="$P $!"
sleep 0.6
fake() { gdbus call --session --dest org.test.Fake --object-path / --method org.test.Fake.Do "$1" "$2" >/dev/null; sleep "${3:-0.4}"; }
tel() { "$BIN" --do "$@"; sleep 0.4; }
get() { gdbus call --session --dest org.nx769j.Telefono --object-path /org/nx769j/Telefono --method org.nx769j.Telefono1.Get "$1" "${2:-}"; }
