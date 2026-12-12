#!/bin/bash
set -euo pipefail

apk_dir=shell/apk/x86_64/25.12.2
mkdir -p packages
cp -- "$apk_dir"/sirpdboy/*.apk packages/

for package in luci-app-unishare unishare webdav2 luci-app-turboacc; do
    directory="$apk_dir/unishare"
    if [[ "$package" == "luci-app-turboacc" ]]; then
        directory="$apk_dir/turboacc"
    fi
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
