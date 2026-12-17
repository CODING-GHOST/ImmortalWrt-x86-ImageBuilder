#!/usr/bin/env bash
set -euo pipefail
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
git init -q "$repo"
git -C "$repo" fetch --depth=1 https://github.com/wukongdaily/apk.git e287f885d30c76dac82d18ef7565147e6140a541
git -C "$repo" checkout -q --detach FETCH_HEAD
src=$repo/run/x86
root=$PWD
if [[ $1 == K618 ]]; then
    # Extract in isolation so the store unpacker never clears ImageBuilder's own packages.
    mkdir -p "$repo/stage/extra-packages" packages
    cd "$repo/stage"
fi
case $1 in
    K612) cp -r "$src"/* extra-packages/ ;;
    K618)
        # Keep foreign kernel/BTF files and old proxy bundles out of the snapshot index.
        cp -r "$src"/{luci-app-store-*_all.run,bandix,luci-app-quickstart,partexp,taskplan} extra-packages/
        ;;
    *) exit 2 ;;
esac
sh "$root/shell/apk-prepare-packages.sh"
if [[ $1 == K618 ]]; then
    for file in packages/*.apk; do
        case ${file##*/} in
            luci-*.apk|taskd-[0-9]*.apk|bandix-[0-9]*.apk|quickstart-[0-9]*.apk) ;;
            *) echo "::error::Unexpected store package: $file"; exit 1 ;;
        esac
    done
    cp packages/*.apk "$root/packages/"
fi
