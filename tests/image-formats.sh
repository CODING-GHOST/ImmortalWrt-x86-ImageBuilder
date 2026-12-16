#!/usr/bin/env bash
set -euo pipefail
builder=$PWD/shell/make-image.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
make() { printf '%s\n' "$@"; }
export -f make
printf 'CONFIG_%s_IMAGES=y\n' GRUB ISO QCOW2 VDI VMDK VHDX ONIE_INSTALLER > .config
printf '%s\n' CONFIG_GRUB_EFI_IMAGES=y CONFIG_TARGET_IMAGES_GZIP=y CONFIG_TARGET_KERNEL_PARTSIZE=32 > expected
cat expected >> .config
cp .config original
CCC_EXT4_EFI_ONLY=0 bash "$builder" PROFILE=generic > args
cmp original .config
printf '%s\n' image PROFILE=generic | cmp - args
CCC_EXT4_EFI_ONLY=1 bash "$builder" PROFILE=generic > args
cmp expected .config
printf '%s\n' image PROFILE=generic ROOTFS_FILESYSTEM=ext4 | cmp - args
