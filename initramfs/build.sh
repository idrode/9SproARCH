#!/bin/bash
# Builds initramfs-nx769j.cpio.gz from the host's own aarch64 binaries and
# their libraries (the laptop runs Arch Linux ARM too). Writes only into
# OUT (default: ./out next to this script). Does not touch the phone.
set -euo pipefail

here=$(cd "$(dirname "$0")" && pwd)
out=${1:-$here/out}
root=$out/root

tools="bash ls cat mount umount mkdir ln rm cp mv sleep seq head tail grep sed
	dmesg uname ip ps free df find setsid sync stty readlink chmod
	cut wc switch_root"

rm -rf "$root"
mkdir -p "$root"/usr/bin "$root"/usr/lib "$root"/dev
ln -s usr/bin "$root"/bin
ln -s usr/bin "$root"/sbin
# /lib must be a real directory: the bootloader unpacks vendor_boot's
# ramdisk first, which has a populated /lib (Android modules), and the
# kernel cannot replace a non-empty directory with a symlink. Only the
# program interpreter is needed there; ld.so finds the rest in /usr/lib.
mkdir -p "$root"/lib
ln -s ../usr/lib/ld-linux-aarch64.so.1 "$root"/lib/ld-linux-aarch64.so.1

copy_lib() {
	local f=$1
	[ -e "$root/usr/lib/$(basename "$f")" ] && return
	cp -L "$f" "$root/usr/lib/"
}

for t in $tools; do
	p=$(command -v "$t")
	cp -L "$p" "$root/usr/bin/$t"
	for lib in $(ldd "$p" | awk '/=>/ { print $3 } /^\t\/.*ld-linux/ { print $1 }'); do
		copy_lib "$lib"
	done
done

# BOOT=arch: /init boots Arch Linux from userdata and falls back to the
# rescue init, kept as /init.rescue. Otherwise /init is the rescue init.
if [ "${BOOT:-rescue}" = arch ]; then
	install -m 0755 "$here/init.arch" "$root/init"
	install -m 0755 "$here/init" "$root/init.rescue"
else
	install -m 0755 "$here/init" "$root/init"
fi
${CC:-cc} -O2 -Wall -o "$root/usr/bin/insmod" "$here/insmod.c"
${CC:-cc} -O2 -Wall -o "$root/usr/bin/rmmod" "$here/rmmod.c"

# Reboot into the bootloader, so a test boot can return to fastboot
# without the key combination.
${CC:-cc} -O2 -Wall -o "$root/usr/bin/reboot-bootloader" "$here/reboot-bootloader.c"

# Kernel modules for the ADSP and the battery: installed from the kernel's
# object tree (KBUILD, default ../build-nx769j), only the chain that the
# init loads, with their dependency files.
kbuild=${KBUILD:-$here/../build-nx769j}
want="qrtr_smd qcom_pd_mapper qcom_q6v5_pas qcom_battmgr"
stage=$out/modules
rm -rf "$stage"
make -s -C "$kbuild" INSTALL_MOD_PATH="$stage" INSTALL_MOD_STRIP=1 modules_install >/dev/null
release=$(ls "$stage/lib/modules")
moddir=$stage/lib/modules/$release
# A real /lib/modules/<release>: vendor_boot's ramdisk brings a populated
# /lib/modules, so a symlink there could not be created.
mkdir -p "$root/lib/modules/$release"
# Dependencies first, in load order, as the host's modprobe resolves them;
# stored uncompressed for the static insmod, with that order in load.order.
for m in $want; do
	modprobe -d "$stage" -S "$release" --show-depends "$m" | awk '$1 == "insmod" { print $2 }'
done | awk '!seen[$0]++' | while read -r f; do
	name=$(basename "$f" .zst)
	zstd -q -d -f "$f" -o "$root/lib/modules/$release/$name"
	echo "$name"
done > "$root/lib/modules/$release/load.order"

# Console device nodes for the first messages, before devtmpfs is mounted.
# cpio carries them without root through its own list format.
list=$out/extra.list
printf '%s\n' 'dir /dev 0755 0 0' 'nod /dev/console 0600 0 0 c 5 1' \
	'nod /dev/kmsg 0600 0 0 c 1 11' > "$list"

# Archive: files from the tree, owned by root, plus the device nodes.
(cd "$root" && find . -mindepth 1 | sort | sed 's|^\./||') > "$out/files.list"
gen=${GEN_INIT_CPIO:-}
if [ -n "$gen" ]; then
	# The kernel's usr/gen_init_cpio, from a built object tree, makes
	# device nodes without root.
	{
		cat "$list"
		while read -r f; do
			src=$root/$f
			if [ -L "$src" ]; then
				echo "slink /$f $(readlink "$src") 0777 0 0"
			elif [ -d "$src" ]; then
				echo "dir /$f 0755 0 0"
			else
				echo "file /$f $src $(stat -c %a "$src") 0 0"
			fi
		done < "$out/files.list"
	} > "$out/initramfs.list"
	"$gen" "$out/initramfs.list" > "$out/initramfs-nx769j.cpio"
else
	(cd "$root" && cpio -o -H newc -R 0:0 --quiet < "$out/files.list") \
		> "$out/initramfs-nx769j.cpio"
fi

# Legacy LZ4, as the stock ramdisks: the bootloader loads vendor_boot's
# legacy LZ4 ramdisk right before this one, and legacy LZ4 has no end
# marker, so the kernel reads the next ramdisk's first bytes as one more
# LZ4 block. Anything but another legacy LZ4 stream fails to unpack there.
lz4 -q -f -l -12 "$out/initramfs-nx769j.cpio" "$out/initramfs-nx769j.cpio.lz4"
rm -f "$out/initramfs-nx769j.cpio" "$out/initramfs-nx769j.cpio.gz"
sha256sum "$out/initramfs-nx769j.cpio.lz4"
du -h "$out/initramfs-nx769j.cpio.lz4"
