#!/bin/bash
# Run as root. Sets up the paths the Goodix TA opens through the QTEE file
# listener, starts qtee_supplicant, runs gfctl, then stops the supplicant.
set -u
# Keep the screen on and unlocked for the whole run: the idle chain (dim, lock, suspend)
# would hide the disc and the lock screen would take the touches.
if [ -z "${FP_INHIBITED:-}" ]; then
	FP_INHIBITED=1 exec systemd-inhibit --what=sleep:idle --who=fp-test \
		--why="fingerprint test" "$0" "$@"
fi
FP=/home/ander/fp-re
STORE=/var/lib/nx769j-fp

# Private copy of the calibration (the TA may write to it); never the real
# persist partition.
if [ ! -d "$STORE/persist" ]; then
	mkdir -p "$STORE"
	cp -a "$FP/persist/fingerprint" "$FP/persist/goodix" "$STORE/persist/" 2>/dev/null ||
		{ mkdir -p "$STORE/persist" && cp -a "$FP/persist/fingerprint" "$FP/persist/goodix" "$STORE/persist/"; }
fi
mkdir -p "$STORE/goodix"
# Android paths the TA uses -> our store.
mkdir -p /mnt/vendor /data/vendor
[ -e /mnt/vendor/persist ] || ln -s "$STORE/persist" /mnt/vendor/persist
[ -e /data/vendor/goodix ] || ln -s "$STORE/goodix" /data/vendor/goodix

export LD_LIBRARY_PATH="$FP/prefix/lib"
"$FP/prefix/bin/qtee_supplicant" > "$FP/supplicant.log" 2>&1 &
SUP=$!
sleep 2
echo "qtee_supplicant pid $SUP"; head -20 "$FP/supplicant.log"

MODE=${1:-}
QML=${FP_QML:-$FP/tools/fp-circle/shell.qml}   # what lights the sensor
# Factory test mode: when goodix/enable_test exists, the TA's gf_fpcore_enroll
# skips validate_auth_token (no Gatekeeper HAT needed). Required for native use.
case "$MODE" in enroll|auth)
	mkdir -p "$STORE/persist/goodix"
	: > "$STORE/persist/goodix/enable_test"
	;;
esac

case "$MODE" in capture|enroll|auth|scan)
	# Light the sensor: white disc on an overlay layer + full backlight.
	BL=/sys/class/backlight/ae94000.dsi.0
	OLD_BL=$(cat $BL/brightness)
	cat $BL/max_brightness > $BL/brightness
	rm -f /run/gf-ready /run/gf-status /run/gf-disc
	# The disc only appears once gfctl is listening for the finger (/run/gf-ready).
	(
		for _ in $(seq 1 180); do [ -e /run/gf-ready ] && break; sleep 0.5; done
		exec sudo -u ander env WAYLAND_DISPLAY=wayland-1 XDG_RUNTIME_DIR=/run/user/1000 \
			${GF_DISC_R:+GF_DISC_R=$GF_DISC_R} ${GF_SENSOR_CX:+GF_SENSOR_CX=$GF_SENSOR_CX} ${GF_SENSOR_CY:+GF_SENSOR_CY=$GF_SENSOR_CY} \
			qs -p "$QML" > "$FP/circle.log" 2>&1
	) &
	CIRCLE=$!
	sleep 1
	;;
esac

# GFCTL = another gfctl binary to test; GF_LOG = where it writes its log.
export GF_LOG=${GF_LOG:-$FP/gfctl.log}
GF_TALOG=${GF_TALOG:-4} "${GFCTL:-$FP/tools/gfctl}" $MODE

case "$MODE" in capture|enroll|auth|scan)
	pkill -u ander -f "qs -p $QML"
	# OLD_BL can be the max left by an earlier run: fall back to the saved level.
	[ "$OLD_BL" -ge "$(cat $BL/max_brightness)" ] && OLD_BL=$(cat /var/lib/systemd/backlight/*ae94000* 2>/dev/null || echo 527)
	echo "$OLD_BL" > $BL/brightness 2>/dev/null || true
	;;
esac

kill "$SUP" 2>/dev/null
wait "$SUP" 2>/dev/null
chown ander:ander "$FP/supplicant.log" "$GF_LOG" "$FP/circle.log" 2>/dev/null
echo "--- supplicant log: $FP/supplicant.log ($(wc -l < "$FP/supplicant.log") lines)"
