#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work=$RUNNER_TEMP/ccc-6.18
out=$root/bin/snapshot-6.18
url=https://downloads.immortalwrt.org/snapshots/targets/x86/64
image=immortalwrt-x86-64-generic-ext4-combined-efi.img.gz
[[ $EFI_MIB =~ ^[1-9][0-9]{1,3}$ && $PROFILE =~ ^[1-9][0-9]{2,4}$ ]]
(( EFI_MIB >= 32 && EFI_MIB <= 1024 && PROFILE >= 512 && PROFILE <= 32768 ))
source shell/snapshot-apks.sh
ccc=$root/tmp/luci-ccc
pw=$root/tmp/passwall2
manifest=immortalwrt-x86-64.manifest
ib=immortalwrt-imagebuilder-x86-64.Linux-x86_64.tar.zst
libraries=$work/libraries
mkdir -p "$work"/{archives,ib,sdk} "$out"
cd "$work"

# Check cached downloads against the current snapshot, including after a cache restore.
fetch() {
    local name=$1
    [[ $name =~ ^[a-zA-Z0-9_.+-]+$ ]]
    awk -v name="$name" '{sub(/^\*/, "", $2); if ($2 == name) print $1 "  " name}' sums > check
    [[ $(wc -l < check) == 1 ]]
    if ! (cd archives && sha256sum --check --strict --status ../check 2>/dev/null); then
        curl -fsSL --retry 4 "$url/$name" -o "archives/$name"
    fi
    (cd archives && sha256sum --check --strict ../check)
    cat check >> "$out/sources.sha256"
}
kernel_abi() {
    awk '$1=="kernel" && $2=="-" {print $3}' "$1"
}

if [[ $1 == resolve ]]; then
    curl -fsSL --retry 4 "$url/sha256sums" -o sums
    awk '$2 ~ /^\*?immortalwrt-sdk-x86-64_.*\.Linux-x86_64\.tar\.zst$/ {sub(/^\*/, "", $2); print $2}' sums > sdk-name
    [[ $(wc -l < sdk-name) == 1 ]]
    # Keep metadata outside the archive cache so restore cannot replace the selected manifest.
    curl -fsSL --retry 4 "$url/$manifest" -o "$manifest"
    curl -fsSL --retry 4 "$url/feeds.buildinfo" -o feeds.buildinfo
    awk -v m="$manifest" '{sub(/^\*/, "", $2); if ($2==m || $2=="feeds.buildinfo") print $1 "  " $2}' sums > "$out/sources.sha256"
    [[ $(wc -l < "$out/sources.sha256") == 2 ]]
    sha256sum --check --strict "$out/sources.sha256"
    abi=$(kernel_abi "$manifest")
    [[ $abi =~ ^6\.18\.[0-9]+~[a-f0-9]+-r[0-9]+$ ]] || {
        echo "::error::快照内核不符合 Linux 6.18 要求 ($abi)"
        exit 1
    }
    snapshot_libraries "$manifest" > "$libraries"
    cat "$libraries"
    bash "$ccc/build-apk.sh" --list > plugins.list
    test -s plugins.list
    echo luci-app-passwall2 >> plugins.list
    snapshot=$(sha256sum sums | cut -d' ' -f1)
    build=$({
        echo "$snapshot"
        git -C "$ccc" rev-parse HEAD
        git -C "$pw" rev-parse HEAD
        sha256sum "$root/shell/"{build-snapshot,snapshot-apks}.sh
    } | sha256sum | cut -d' ' -f1)
    printf 'snapshot=%s\nbuild=%s\n' "$snapshot" "$build" >> "$GITHUB_OUTPUT"
    exit 0
fi

mapfile -t plugins < plugins.list
abi=$(kernel_abi "$manifest")
if [[ $1 == sdk ]]; then
    sdk=$(<sdk-name)
    fetch "$sdk"
    fetch "$ib"
    if [[ -f apks/SHA256SUMS ]] && verify_snapshot_apks "$work/apks" "$libraries" "${plugins[@]}"; then
        echo 'Verified cached SDK plugins and ABI libraries'
        exit 0
    fi
    tar --zstd -xf "archives/$sdk" -C sdk --strip-components=1
    cd sdk
    # The SDK pins base. Pin the remaining feeds to the same target build.
    grep -E '^src-git(-full)?[[:space:]]+(--root=package[[:space:]]+)?base[[:space:]]' feeds.conf.default > feeds.conf
    cat ../feeds.buildinfo >> feeds.conf
    for pkg in "${plugins[@]}"; do
        if [[ $pkg == luci-app-passwall2 ]]; then
            cp -R "$pw/$pkg" package/
        else
            cp -R "$ccc/$pkg" package/
        fi
    done
    if [[ ! -f feeds/.snapshot-ready ]]; then
        ./scripts/feeds update -a
        touch feeds/.snapshot-ready
    fi
    ./scripts/feeds install luci-base luci-mod-system python3 python3-ctypes curl strongswan
    printf 'CONFIG_PACKAGE_%s=m\n' "${plugins[@]}" >> .config
    make defconfig
    for pkg in "${plugins[@]}"; do
        grep -Eq "^CONFIG_PACKAGE_$pkg=(m|y)$" .config
        make -j2 "package/$pkg/compile" V=s
    done
    snapshot_files bin/packages/x86_64/base "$libraries" "${plugins[@]}" > ../selected
    mkdir -p ../apks
    # An invalid cache may contain multiple versions of the same plugin.
    find ../apks -maxdepth 1 -type f -name '*.apk' -delete
    while read -r apk; do
        cp "$apk" ../apks/
        (cd ../apks && sha256sum "${apk##*/}")
    done < ../selected > ../apks/SHA256SUMS
    verify_snapshot_apks "$work/apks" "$libraries" "${plugins[@]}"
    exit 0
fi

[[ $1 == image ]]
verify_snapshot_apks "$work/apks" "$libraries" "${plugins[@]}"
tar --zstd -xf "archives/$ib" -C ib --strip-components=1
cd ib
grep -Eq '^KERNEL_PATCHVER[[:space:]]*:?=[[:space:]]*6\.18$' target/linux/x86/Makefile
mkdir -p files
cp -a "$root/files/." files/
cp -a "$root/shell" .
# Only pass the SDK's verified library and plugin selection to the shared staging step.
pm=shell/apk/partition-manager
mkdir -p "$pm"
snapshot_files "$work/apks" "$libraries" "${plugins[@]}" | while read -r apk; do
    cp -v "$apk" "$pm/"
done
cp "$work/plugins.list" "$work/apks/SHA256SUMS" "$pm/"
cp "$work/apks/SHA256SUMS" "$out/sdk-apks.sha256"
(cd "$root" && sha256sum --strict --check shell/apk/x86_64/25.12.2/router-apks.sha256)
built_at=$(TZ=Etc/GMT-8 date '+%F %T UTC+8')
printf '{"repository":"%s","tag":"snapshot-6.18-%s-%s","asset":"%s","guard":1,"built_at":"%s"}\n' \
    "$GITHUB_REPOSITORY" "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT" "$image" "$built_at" > files/www/router-release.json
docker=no
if [[ $INCLUDE_DOCKER == true ]]; then docker=yes; fi
ROUTER_TARGET=K618 SNAPSHOT_WORK="$work" INCLUDE_DOCKER="$docker" bash "$root/x86-64/build.sh"
cd bin/targets/x86/64
shopt -s nullglob
manifests=(immortalwrt-x86-64*.manifest)
[[ ${#manifests[@]} == 1 ]]
manifest=${manifests[0]}
[[ $(kernel_abi "$manifest") == "$abi" ]]
bash "$root/shell/verified-proxy-apks.sh" verify "$manifest"
bash "$root/shell/router-packages.sh" K618 "$work/plugins.list" "$docker" "$manifest" | tee "$out/packages.md"
while read -r line; do
    grep -Fxq "$line" "$manifest" || { echo "::error::成品缺少 $line"; exit 1; }
done < "$libraries"
for pkg in "${plugins[@]}" adguardhome sing-box kmod-nft-tproxy; do
    grep -q "^$pkg - " "$manifest"
done
awk -v name="$image" '{sub(/^\*?(\.\/)?/, "", $2); if ($2==name) print $1 "  " name}' sha256sums > "$image.sha256"
sha256sum --check --strict "$image.sha256"
python3 "$root/tools/check_image.py" "$image" --root-mib "$PROFILE" --efi-mib "$EFI_MIB" \
    --require-guard --partition-report "$out/partitions.md"
"$root/files/usr/sbin/router-gpt" verify-image "$image"
cp "$image" "$image.sha256" "$manifest" "$out/"
{
    echo "### CCC-WRT x86/64 · Linux $abi"
    echo "- ImageBuilder repo $GITHUB_SHA"
    echo "- luci-ccc $(git -C "$ccc" rev-parse HEAD)"
    echo "- PassWall2 $(git -C "$pw" rev-parse HEAD)"
    cat "$out/packages.md" "$out/partitions.md"
} | tee "$out/build.md" >> "$GITHUB_STEP_SUMMARY"
