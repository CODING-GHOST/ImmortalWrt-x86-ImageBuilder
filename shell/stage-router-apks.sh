#!/bin/bash
set -euo pipefail

apk_dir=shell/apk/x86_64/25.12.2
mkdir -p packages
cp -- "$apk_dir"/sirpdboy/*.apk packages/

for package in luci-app-unishare unishare webdav2 luci-app-turboacc luci-app-kucat-config luci-i18n-kucat-config-zh-cn luci-app-advanced-uninstall; do
    case "$package" in
        luci-app-turboacc) directory="$apk_dir/turboacc" ;;
        luci-app-kucat-config|luci-i18n-kucat-config-zh-cn) directory="$apk_dir/kucat-config" ;;
        luci-app-advanced-uninstall) directory="$apk_dir/advanced-uninstall" ;;
        *) directory="$apk_dir/unishare" ;;
    esac
    apks=("$directory/$package"-[0-9]*.apk)
    if [[ ${#apks[@]} -ne 1 || ! -s "${apks[0]}" ]]; then
        echo "Error: expected exactly one non-empty $package APK in $directory" >&2
        exit 1
    fi
    cp -- "${apks[0]}" packages/
done

while read -r sha256 path; do
    apk_file="packages/${path##*/}"
    curl --fail --silent --show-error --location --connect-timeout 15 --max-time 150 --retry 3 \
        "https://repo.istoreos.com/repo-apk/$path" --output "$apk_file"
    printf '%s  %s\n' "$sha256" "$apk_file" | sha256sum --check
done < shell/router-x86-25.12.2-istore.sha256
