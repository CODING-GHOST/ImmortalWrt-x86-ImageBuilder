#!/bin/bash
set -euo pipefail

apk_dir=shell/apk/x86_64/25.12.2
mkdir -p packages
bash shell/verified-proxy-apks.sh stage packages

# Independent of the six archived SDK packages.
pm_dir=shell/apk/partition-manager
(cd "$pm_dir" && sha256sum -c --strict SHA256SUMS)
test -s "$pm_dir/plugins.list"
while IFS= read -r plugin; do
    [[ $plugin =~ ^luci-app-[a-z0-9][a-z0-9_-]*$ ]] || exit 1
    plugins=("$pm_dir"/"$plugin"-[0-9]*.apk)
    [[ ${#plugins[@]} -eq 1 && -s "${plugins[0]}" ]] || { echo "缺少唯一的 $plugin APK" >&2; exit 1; }
    grep -Fqx "$(cd "$pm_dir" && sha256sum "${plugins[0]##*/}")" "$pm_dir/SHA256SUMS"
    cp -- "${plugins[0]}" packages/
done < "$pm_dir/plugins.list"

if [[ ${ROUTER_TARGET:-K612} == K618 ]]; then
    while read -r name _ version; do
        cp -- "$pm_dir/$name-$version.apk" packages/
    done < "${SNAPSHOT_WORK:?}/libraries"
fi

# VUM 原版 APK 独立于 SDK 缓存，校验通过后才导入。
vum_apk="$apk_dir/vum/luci-app-uninstall-1.2.7-r1.apk"
vum_sha256=da1b9dabee77170f77e40ce9495793b40b826b6382fb021ad5d7a612ebcc4469
printf '%s  %s\n' "$vum_sha256" "$vum_apk" | sha256sum -c -
cp -- "$vum_apk" packages/

cp -- "$apk_dir"/sirpdboy/*.apk packages/

for package in luci-app-unishare unishare webdav2 luci-app-turboacc luci-app-kucat-config luci-i18n-kucat-config-zh-cn; do
    case "$package" in
        luci-app-turboacc) directory="$apk_dir/turboacc" ;;
        luci-app-kucat-config|luci-i18n-kucat-config-zh-cn) directory="$apk_dir/kucat-config" ;;
        *) directory="$apk_dir/unishare" ;;
    esac
    apks=("$directory/$package"-[0-9]*.apk)
    if [[ ${#apks[@]} -ne 1 || ! -s "${apks[0]}" ]]; then
        echo "Error: expected exactly one non-empty $package APK in $directory" >&2
        exit 1
    fi
    cp -- "${apks[0]}" packages/
done

# iStore rebuilds metadata under unchanged filenames. Pin those APKs with the image.
istore_tmp=$(mktemp -d)
trap 'rm -rf "$istore_tmp"' EXIT
while read -r sha256 path; do
    if [[ $path == all/meta/* ]]; then
        apk_file="$apk_dir/istore-meta/${path##*/}"
    else
        apk_file="$istore_tmp/${path##*/}"
        curl --fail --silent --show-error --location --connect-timeout 15 --max-time 150 --retry 3 \
            "https://repo.istoreos.com/repo-apk/$path" --output "$apk_file"
    fi
    printf '%s  %s\n' "$sha256" "$apk_file" | sha256sum -c -
    cp -- "$apk_file" packages/
done < shell/router-x86-25.12.2-istore.sha256
