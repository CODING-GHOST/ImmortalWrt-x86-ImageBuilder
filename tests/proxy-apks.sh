#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
touch "$tmp/luci-app-passwall-0.apk"
bash shell/verified-proxy-apks.sh stage "$tmp"
test ! -e "$tmp/luci-app-passwall-0.apk"
test -s "$tmp/proxy-versions.mk"
for file in "$tmp"/*.apk; do
    name=${file##*/}
    [[ $name =~ ^(luci-.*)-([0-9][0-9.~a-z-]*)\.apk$ ]]
    pkg=${BASH_REMATCH[1]}
    version=${BASH_REMATCH[2]}
    grep -Fxq "$pkg" shell/router-x86-25.12.2.packages
    grep -Fq "$pkg=$version" "$tmp/proxy-versions.mk"
    echo "$pkg - $version"
done > "$tmp/manifest"
bash shell/verified-proxy-apks.sh verify "$tmp/manifest"
sed -i '/^luci-app-homeproxy /d' "$tmp/manifest"
if bash shell/verified-proxy-apks.sh verify "$tmp/manifest" >/dev/null; then exit 1; fi
