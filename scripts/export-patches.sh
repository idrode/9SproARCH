#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
# Regenerates kernel/patches from a linux-perpetua tree.
# Usage: scripts/export-patches.sh KERNEL_TREE [BRANCH]
set -eu
repo=$(cd "$(dirname "$0")/.." && pwd)
tree=${1:?usage: export-patches.sh KERNEL_TREE [BRANCH]}
branch=${2:-redmagic/9spro}
base=$(cat "$repo/kernel/BASE")
git -C "$tree" merge-base --is-ancestor "$base" "$branch"
rm -f "$repo"/kernel/patches/*.patch
git -C "$tree" format-patch -q --zero-commit --no-signature \
	-o "$repo/kernel/patches" "$base..$branch"
echo "$(ls "$repo"/kernel/patches/*.patch | wc -l) patches"
