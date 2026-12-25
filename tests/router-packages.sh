#!/usr/bin/env bash
set -euo pipefail
export LC_ALL=C
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
echo luci-app-btop > "$tmp/plugins"
for target in K612 K618; do
    required="$tmp/$target"
    bash shell/router-packages.sh "$target" "$tmp/plugins" no > "$required"
    grep '^luci-' "$required" > "$required.luci"
    for name in luci-app-{btop,homeproxy,passwall,passwall2,openclash,store,quickstart,turboacc,unishare,samba4} luci-theme-kucat zsh; do
        grep -Fxq "$name" "$required"
    done
    if grep -Fxq luci-i18n-dockerman-zh-cn "$required"; then exit 1; fi
    bash shell/router-packages.sh "$target" "$tmp/plugins" true > "$required.docker"
    grep -Fxq luci-i18n-dockerman-zh-cn "$required.docker"
    if grep -qi tailscale "$required" "$required.docker"; then exit 1; fi
    awk '{print $1 " - 1.0-r1"}' "$required" > "$tmp/manifest"
    bash shell/router-packages.sh "$target" "$tmp/plugins" no "$tmp/manifest"
    sed -i.bak '/^luci-app-homeproxy /d' "$tmp/manifest"
    if bash shell/router-packages.sh "$target" "$tmp/plugins" no "$tmp/manifest" > "$tmp/result"; then exit 1; fi
    grep -q 'Missing required packages: luci-app-homeproxy' "$tmp/result"
done
cmp "$tmp/K612.luci" "$tmp/K618.luci"
grep -Fxq iptables-zz-legacy "$tmp/K612"
grep -Fxq iptables-nft "$tmp/K618"
if grep -Eq '^(kmod-fb|python3-email$|python3-pkg-resources$|.*-legacy$)' "$tmp/K618"; then exit 1; fi
