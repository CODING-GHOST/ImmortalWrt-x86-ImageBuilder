#!/bin/bash
set -euo pipefail

output_dir=${1:?Specify the APK output directory}

# 使用 25.12.2 SDK 自带的 feeds，并固定第三方源码。
cp feeds.conf.default feeds.conf
cat >> feeds.conf <<'EOF'

src-git nas https://github.com/linkease/nas-packages.git^a3f9f1053732101739fcd832f98f8c999f9e7476
src-git nas_luci https://github.com/linkease/nas-packages-luci.git^4b5cec731597b60b9644635ca72983655d2aa58f
src-git turboacc https://github.com/chenmozhijin/turboacc.git^530092c532839efb96e9f328d34dbf3adff4b557
EOF
./scripts/feeds update -a
./scripts/feeds install golang
./scripts/feeds install -p nas webdav2 unishare
./scripts/feeds install -p nas_luci luci-app-unishare
./scripts/feeds install -p turboacc luci-app-turboacc

# 只用目标固件已有的卸载模块，首次启动不自动开启加速功能。
sed -i "s/'1'$/'0'/" feeds/turboacc/luci-app-turboacc/root/etc/config/turboacc
cat >> .config <<'EOF'

CONFIG_PACKAGE_webdav2=m
CONFIG_PACKAGE_unishare=m
CONFIG_PACKAGE_luci-app-unishare=m
CONFIG_PACKAGE_luci-app-turboacc=m
CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_BBR_CCA=y
CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_OFFLOADING=y
CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_NFT_FULLCONE=y
# CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_SHORTCUT_FE is not set
# CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_SHORTCUT_FE_CM is not set
# CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_SHORTCUT_FE_DRV is not set
EOF
make defconfig
make -j"$(nproc)" V=s \
    package/webdav2/compile package/unishare/compile \
    package/luci-app-unishare/compile package/luci-app-turboacc/compile

mkdir -p "$output_dir/unishare" "$output_dir/turboacc"
for package in webdav2 unishare luci-app-unishare luci-app-turboacc; do
    mapfile -t apks < <(find bin/packages -type f -name "$package-[0-9]*.apk")
    if [[ ${#apks[@]} -ne 1 || ! -s "${apks[0]}" ]]; then
        echo "Error: expected exactly one non-empty APK built for $package" >&2
        exit 1
    fi
    if [[ "$package" == "luci-app-turboacc" ]]; then
        cp -- "${apks[0]}" "$output_dir/turboacc/"
    else
        cp -- "${apks[0]}" "$output_dir/unishare/"
    fi
done
