#!/bin/bash
set -eu
# GNU make discovers this entry point on each recursive call in this directory.
# Never replace an existing GNUmakefile or preload files into unrelated submakes.
if [[ -n ${HOMEPROXY_CHECKED:-} || -n ${PASSWALL2_CHECKED:-} ]]; then
    entry="$(cd "$(dirname "$0")" && pwd)/imagebuilder.mk"
    [[ -f Makefile && -f "$entry" && ! -e GNUmakefile ]] || {
        echo 'Expected ImageBuilder Makefile and an unused GNUmakefile path' >&2
        exit 1
    }
    ln -s "$entry" GNUmakefile
    trap 'unlink GNUmakefile' EXIT
fi
make image "$@"
