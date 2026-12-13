#!/bin/bash
# Only change the package's first-run template. Never edit /etc/config/passwall2.
set -euo pipefail
root=${1:?missing ImageBuilder rootfs}
geo=${2:?missing GeoIP/GeoSite directory}
template=$root/usr/share/passwall2/0_default_config
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# Order is significant. A network-only rule would match every TCP/UDP connection.
# Use a reserved name for the custom proxy slot until the user supplies a domain.
while read -r name target domain ip network port; do
    {
        printf "config shunt_rules '%s'\n\toption remarks '%s'\n" "$name" "$name"
        printf "\toption network '%s'\n" "$network"
        if [[ $domain != - ]]; then printf "\toption domain_list '%s'\n" "$domain"; fi
        if [[ $ip != - ]]; then printf "\toption ip_list '%s'\n" "$ip"; fi
        if [[ $port != - ]]; then printf "\toption port '%s'\n" "$port"; fi
        echo
    } >> "$tmp/rules"
    if [[ $target != - ]]; then
        printf "\toption %s '%s'\n" "$name" "$target" >> "$tmp/routes"
    fi
done <<'RULES'
Direct     _direct  domain:localhost          -        tcp,udp -
Proxy      _default full:proxy.invalid        -        tcp,udp -
DirectGame _direct  geosite:category-games@cn -        tcp,udp -
ProxyGame  _default geosite:category-games    -        tcp,udp -
OpenAI     _default geosite:openai            -        tcp,udp -
Google     _default geosite:google            -        tcp,udp -
GitHub     _default geosite:github            -        tcp,udp -
Telegram   _default geosite:telegram          -        tcp,udp -
Netflix    _default geosite:netflix           -        tcp,udp -
Microsoft  -        geosite:microsoft         -        tcp,udp -
GFW        _default geosite:gfw               -        tcp,udp -
China      _direct  geosite:cn                geoip:cn tcp,udp -
QUIC       -        -                         -        udp     443
UDP        -        -                         -        udp     -
RULES

# Keep upstream global settings, example node and other regional rules.
# Fail on unknown templates instead of duplicating sections or editing a different node.
grep -qx "config nodes 'rulenode'" "$template"
grep -qx "config shunt_rules 'China'" "$template"
awk -v rules="$tmp/rules" -v routes="$tmp/routes" '
    /^config / {skip=0; node=0}
    /^config shunt_rules / {
        if ($3 == "\047China\047") {
            while ((getline line < rules) > 0) print line
            skip=1
        } else if ($3 !~ /^\047(Iran|Russia_Block|Russia)\047$/) exit 1
    }
    /^config nodes / && $3 == "\047rulenode\047" {node=1}
    !skip {print}
    node && $2 == "protocol" && $3 == "\047_shunt\047" {
        while ((getline line < routes) > 0) print line
        found++
    }
    END {if (found != 1) exit 1}
' "$template" > "$tmp/defaults"

# Use the target APK and its musl loader on the x86-64 build host.
for list in $(grep -Eo "geo(site|ip):[a-z0-9@-]+" "$tmp/rules"); do
    kind=${list%:*}
    case $kind in
        geosite) data=$geo/GeoSite.dat ;;
        geoip) data=$geo/GeoIP.dat ;;
    esac
    echo "PassWall 2: checking $list"
    "$root/lib/ld-musl-x86_64.so.1" --library-path "$root/lib:$root/usr/lib" \
        "$root/usr/bin/geoview" -type "$kind" -action convert -input "$data" \
        -list "${list#*:}" -output "$tmp/$list.srs" -lowmem=true
    test -s "$tmp/$list.srs"
done
mkdir -p "$root/usr/share/v2ray"
install -m644 "$geo/GeoSite.dat" "$root/usr/share/v2ray/geosite.dat"
install -m644 "$geo/GeoIP.dat" "$root/usr/share/v2ray/geoip.dat"
install -m644 "$tmp/defaults" "$template"
