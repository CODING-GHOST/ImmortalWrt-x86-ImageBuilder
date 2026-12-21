#!/bin/bash
set -eu
# ImageBuilder clears MAKEFLAGS before _call_image. Set the output formats
# in the extracted builder's config so recursive image targets see them too.
if [[ ${CCC_EXT4_EFI_ONLY:-} == 1 ]]; then
    grep -qx 'CONFIG_GRUB_EFI_IMAGES=y' .config
    grep -qx 'CONFIG_TARGET_IMAGES_GZIP=y' .config
    sed -Ei '/^CONFIG_(GRUB|ISO|QCOW2|VDI|VMDK|VHDX|ONIE_INSTALLER)_IMAGES=y$/d' .config
    set -- "$@" ROOTFS_FILESYSTEM=ext4
fi
# GNU make discovers this entry point on each recursive call in this directory.
# Never replace an existing GNUmakefile or preload files into unrelated submakes.
if [[ -n ${HOMEPROXY_CHECKED:-} || -n ${PASSWALL2_CHECKED:-} || -n ${WATCHDOG_CHECKED:-} ]]; then
    entry="$(cd "$(dirname "$0")" && pwd)/imagebuilder.mk"
    [[ -f Makefile && -f "$entry" && ! -e GNUmakefile ]] || {
        echo 'Expected ImageBuilder Makefile and an unused GNUmakefile path' >&2
        exit 1
    }
    ln -s "$entry" GNUmakefile
    trap 'unlink GNUmakefile' EXIT
fi
make image "$@"
