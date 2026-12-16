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
mkdir -p "$work"/{sdk,ib} "$out"

# Resolve all three files against one index. Fail closed on a snapshot rotation.
cd "$work"
curl -fsSL --retry 4 "$url/sha256sums" -o sums
fetch() {
    local name=$1
    [[ $name =~ ^[a-zA-Z0-9_.+-]+$ ]]
    awk -v name="$name" '{sub(/^\*/, "", $2); if ($2 == name) print $1 "  " name}' sums > check
    [[ $(wc -l < check) == 1 ]]
    curl -fsSL --retry 4 "$url/$name" -o "$name"
    sha256sum --check --strict check
    cat check >> "$out/sources.sha256"
}
kernel_abi() {
    awk '$1=="kernel" && $2=="-" {print $3}' "$1"
}
fetch immortalwrt-x86-64.manifest
abi=$(kernel_abi immortalwrt-x86-64.manifest)
[[ $abi =~ ^6\.18\.[0-9]+~[a-f0-9]+-r[0-9]+$ ]] || {
    echo "::error::快照内核不符合 Linux 6.18 要求 ($abi)"
    exit 1
}
sdk=$(awk '$2 ~ /^\*?immortalwrt-sdk-x86-64_.*\.Linux-x86_64\.tar\.zst$/ {sub(/^\*/, "", $2); print $2}' sums)
ib=immortalwrt-imagebuilder-x86-64.Linux-x86_64.tar.zst
fetch "$sdk"
fetch "$ib"
tar --zstd -xf "$sdk" -C sdk --strip-components=1
tar --zstd -xf "$ib" -C ib --strip-components=1
grep -Eq '^KERNEL_PATCHVER[[:space:]]*:?=[[:space:]]*6\.18$' ib/target/linux/x86/Makefile

# Build the LuCI packages locally, with no release APKs or stable SDK cache.
cd sdk
ccc=$root/tmp/luci-ccc
pw=$root/tmp/passwall2
bash "$ccc/build-apk.sh" --list > "$work/plugins.list"
test -s "$work/plugins.list"
mapfile -t plugins < "$work/plugins.list"
for pkg in "${plugins[@]}"; do
    cp -R "$ccc/$pkg" package/
done
cp -R "$pw/luci-app-passwall2" package/
plugins+=(luci-app-passwall2)
./scripts/feeds update -a
./scripts/feeds install luci-base luci-mod-system python3 python3-ctypes curl strongswan
printf 'CONFIG_PACKAGE_%s=m\n' "${plugins[@]}" >> .config
make defconfig
mkdir -p "$work/ib/packages"
for pkg in "${plugins[@]}"; do
    grep -Eq "^CONFIG_PACKAGE_$pkg=(m|y)$" .config
    make -j2 "package/$pkg/compile" V=s
    mapfile -t apks < <(find bin/packages -type f -name "$pkg-[0-9]*.apk")
    [[ ${#apks[@]} == 1 ]]
    cp "${apks[0]}" "$work/ib/packages/"
done

cd "$work/ib"
mkdir -p files; cp -a "$root/files/." files/
mkdir -p shell
cp "$root"/shell/{make-image.sh,imagebuilder.mk,passwall2.mk,passwall2-defaults.sh,passwall2-matches.conf} shell/
built_at=$(TZ=Etc/GMT-8 date '+%F %T UTC+8')
printf '{"repository":"%s","tag":"snapshot-6.18-%s-%s","asset":"%s","guard":1,"built_at":"%s"}\n' \
    "$GITHUB_REPOSITORY" "$GITHUB_RUN_ID" "$GITHUB_RUN_ATTEMPT" "$image" "$built_at" > files/www/router-release.json
export PASSWALL2_GEO=$work/geo PASSWALL2_CHECKED=$work/passwall2-checked
mkdir -p "$PASSWALL2_GEO"
geo=https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download
curl -fsSL --retry 4 "$geo/geoip.dat" -o "$PASSWALL2_GEO/GeoIP.dat"
curl -fsSL --retry 4 "$geo/geosite.dat" -o "$PASSWALL2_GEO/GeoSite.dat"
mapfile -t packages < <(awk 'NF && !/^#/ {print $1}' "$root/shell/router-x86-6.18.packages")
if [[ $INCLUDE_DOCKER == true ]]; then packages+=(luci-i18n-dockerman-zh-cn); fi
bash shell/make-image.sh PROFILE=generic CONFIG_TARGET_KERNEL_PARTSIZE="$EFI_MIB" \
    ROOTFS_PARTSIZE="$PROFILE" FILES="$PWD/files" DISABLED_SERVICES=sshd \
    PACKAGES="${packages[*]} ${plugins[*]}"
test -f "$PASSWALL2_CHECKED"
cd bin/targets/x86/64
shopt -s nullglob
manifests=(immortalwrt-x86-64*.manifest)
[[ ${#manifests[@]} == 1 ]]
manifest=${manifests[0]}
[[ $(kernel_abi "$manifest") == "$abi" ]]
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
    cat "$out/partitions.md"
} | tee "$out/build.md" >> "$GITHUB_STEP_SUMMARY"
