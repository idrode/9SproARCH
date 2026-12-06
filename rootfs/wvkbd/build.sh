#!/bin/sh
# Build wvkbd 0.21 with the phone keyboard (iPad-like Spanish layout: flicks, accents, floating top row).
# Run inside a clean wvkbd 0.21 source tree: sh /path/to/build.sh
set -e
here=$(dirname "$(readlink -f "$0")")
patch -p1 --forward < "$here/0001-phone-keyboard.patch" || true
# the Makefile only copies config.mobintl.h when build-mobintl/config.h is missing
mkdir -p build-mobintl && cp config.mobintl.h build-mobintl/config.h
make
echo "install: sudo make install PREFIX=/usr/local ; start with: wvkbd-mobintl -H 400 -L 260"
