#!/usr/bin/env bash
# Print the target's required packages, or compare them with an installed manifest.
set -euo pipefail
export LC_ALL=C
here=$(cd "$(dirname "$0")" && pwd)
case ${1:?Specify K612 or K618} in
    K612) profile=25.12.2 ;;
    K618) profile=6.18 ;;
    *) exit 2 ;;
esac
[[ -s $2 && -s $here/router-x86-common.packages && -s $here/router-x86-$profile.packages ]] || exit 1
selection() {
    awk 'NF && !/^#/ {print $1}' "$here/router-x86-common.packages" \
        "$here/router-x86-$profile.packages" "${2:?Missing plugin list}"
    case $3 in
        true|yes) echo luci-i18n-dockerman-zh-cn ;;
        false|no) ;;
        *) exit 2 ;;
    esac
}
if [[ $# == 3 ]]; then
    selection "$@" | sort -u
    exit 0
fi
[[ $# == 4 && -s $4 ]] || exit 2
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
selection "$@" | sort -u > "$tmp/expected"
awk '$2=="-" {print $1}' "$4" | sort -u > "$tmp/installed"
comm -23 "$tmp/expected" "$tmp/installed" > "$tmp/missing"
echo "### $1 软件包核对"
echo "清单要求 $(wc -l < "$tmp/expected") 项，成品含依赖共 $(wc -l < "$tmp/installed") 项。"
if [[ -s $tmp/missing ]]; then
    echo "::error::Missing required packages: $(paste -sd ' ' "$tmp/missing")"
    exit 1
fi
echo "全部必选软件包已安装。"
