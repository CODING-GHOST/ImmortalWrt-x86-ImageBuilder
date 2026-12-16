#!/bin/bash
# Only change the package's first-run template. Never edit /etc/config/passwall2.
set -euo pipefail
root=${1:?missing ImageBuilder rootfs}
geo=${2:?missing GeoIP/GeoSite directory}
template=$root/usr/share/passwall2/0_default_config
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
anchor=China
if grep -qx "config shunt_rules 'CN'" "$template"; then
    # PassWall2 26.12 groups the five built-in Chinese rules under CN.
    grep -Eq "^[[:space:]]+option shunt_group 'CN'$" "$template"
    anchor=CN
fi

# Merge public domain/IP lists with the GeoSite categories in the table below.
declare -A matches=()
section=
while IFS= read -r line; do
    line=${line%$'\r'}
    [[ -z $line || $line == '#'* ]] && continue
    if [[ $line =~ ^\[([A-Za-z]+\.(domain_list|ip_list))\]$ ]]; then
        section=${BASH_REMATCH[1]}
        continue
    fi
    [[ -n $section && $line =~ ^[a-z0-9.:/-]+$ ]] || exit 1
    matches[$section]+="$line"$'\n'
done < "$(dirname "$0")/passwall2-matches.conf"

# A network-only rule would match every connection. Require the VM match lists.
for key in DirectGame.domain_list DirectGame.ip_list ProxyGame.domain_list \
           Direct.domain_list Direct.ip_list GooglePlay.domain_list Proxy.ip_list; do
    [[ -n ${matches[$key]:-} ]] || { echo "Missing PassWall 2 list: $key" >&2; exit 1; }
done
while read -r name target domain ip network port; do
    domain=${matches[$name.domain_list]:-}${domain#-}
    ip=${matches[$name.ip_list]:-}${ip#-}
    {
        printf "config shunt_rules '%s'\n\toption remarks '%s'\n" "$name" "$name"
        if [[ $anchor == CN ]]; then printf "\toption group 'CN'\n"; fi
        printf "\toption network '%s'\n" "$network"
        if [[ -n $domain ]]; then printf "\toption domain_list '%s'\n" "${domain%$'\n'}"; fi
        if [[ -n $ip ]]; then printf "\toption ip_list '%s'\n" "${ip%$'\n'}"; fi
        if [[ $port != - ]]; then printf "\toption port '%s'\n" "$port"; fi
        echo
    } >> "$tmp/rules"
    if [[ $target != - ]]; then
        printf "\toption %s '%s'\n" "$name" "$target" >> "$tmp/routes"
    fi
done <<'RULES'
DirectGame _direct  geosite:category-games@cn -        tcp,udp -
ProxyGame  examplenode geosite:category-games -        tcp,udp -
Direct     _direct  domain:localhost          -        tcp,udp -
GooglePlay examplenode -                      -        tcp,udp -
Netflix    examplenode geosite:netflix        -        tcp,udp -
OpenAI     examplenode geosite:openai         -        tcp,udp -
Proxy      examplenode -                      -        tcp,udp -
Google     examplenode geosite:google         -        tcp,udp -
GitHub     examplenode geosite:github         -        tcp,udp -
Telegram   examplenode geosite:telegram       -        tcp,udp -
Microsoft  -        geosite:microsoft         -        tcp,udp -
GFW        examplenode geosite:gfw            -        tcp,udp -
China      _direct  geosite:cn                geoip:cn tcp,udp -
QUIC       -        -                         -        udp     443
UDP        -        -                         -        udp     -
RULES

# Keep upstream global settings, example node and other regional rules.
# Fail on unknown templates instead of duplicating sections or editing a different node.
grep -qx "config nodes 'rulenode'" "$template"
grep -qx "config nodes 'examplenode'" "$template"
grep -qx "config shunt_rules '$anchor'" "$template"
awk -v rules="$tmp/rules" -v routes="$tmp/routes" -v anchor="$anchor" '
    /^config / {skip=0; node=0}
    /^config shunt_rules / {
        if (anchor == "CN" && $3 ~ /^\047(DirectFront|ProxyFront|DirectGame|ProxyGame)\047$/) {
            skip=1
        } else if ($3 == "\047" anchor "\047") {
            inserted++
            while ((getline line < rules) > 0) print line
            skip=1
        } else if ($3 !~ /^\047(Iran|Russia_Block|Russia)\047$/) exit 1
    }
    /^config nodes / && $3 == "\047rulenode\047" {node=1}
    node && $2 == "default_node" && $3 == "\047examplenode\047" {
        sub(/examplenode/, "_direct")
        fallback++
    }
    !skip {print}
    node && $2 == "protocol" && $3 == "\047_shunt\047" {
        while ((getline line < routes) > 0) print line
        found++
    }
    END {if (found != 1 || fallback != 1 || inserted != 1) exit 1}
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
