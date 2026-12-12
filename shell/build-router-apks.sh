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
./scripts/feeds install golang curl luci-base luci-app-package-manager
./scripts/feeds install -p nas webdav2 unishare
./scripts/feeds install -p nas_luci luci-app-unishare
./scripts/feeds install -p turboacc luci-app-turboacc

# 上游仓库根目录就是 LuCI 包，使用目标 SDK 生成 APK。
kucat_source=package/luci-app-kucat-config
git init -q "$kucat_source"
git -C "$kucat_source" fetch --depth=1 https://github.com/sirpdboy/luci-app-kucat-config.git e51de5e4f9c98c234777c26948ff454a2ae3dc99
git -C "$kucat_source" checkout -q --detach FETCH_HEAD
# 以 APK 默认配置随固件安装，升级时由 conffiles 保留用户的配置。
cp -- "$(dirname "$0")/kucat-default.config" "$kucat_source/root/etc/config/kucat"

# 保留上游项目的包名和菜单，使用 25.12.2 原生页面及软件包管理后端。
uninstall_source=package/luci-app-advanced-uninstall
uninstall_assets="$(dirname "$0")/luci-app-advanced-uninstall"
git init -q "$uninstall_source"
git -C "$uninstall_source" fetch --depth=1 https://github.com/Linsen-Gao/luci-app-advanced-uninstall.git bb04df40b1fefbeb6ef467de83c1d05c2c1e7e59
git -C "$uninstall_source" checkout -q --detach FETCH_HEAD
cp -- "$uninstall_assets/Makefile" "$uninstall_assets/main.js" "$uninstall_source/"
sed -i 's/"luci-app-advanced-uninstall"/"luci-app-package-manager"/g' \
    "$uninstall_source/root/usr/share/luci/menu.d/luci-app-advanced-uninstall.json"

# 只用目标固件已有的卸载模块，首次启动不自动开启加速功能。
sed -i "s/'1'$/'0'/" feeds/turboacc/luci-app-turboacc/root/etc/config/turboacc
cat >> .config <<'EOF'

CONFIG_PACKAGE_webdav2=m
CONFIG_PACKAGE_unishare=m
CONFIG_PACKAGE_luci-app-unishare=m
CONFIG_PACKAGE_luci-app-turboacc=m
CONFIG_PACKAGE_luci-base=m
CONFIG_LUCI_LANG_zh_Hans=m
CONFIG_PACKAGE_luci-app-kucat-config=m
CONFIG_PACKAGE_luci-app-advanced-uninstall=m
CONFIG_PACKAGE_luci-i18n-kucat-config-zh-cn=m
CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_BBR_CCA=y
CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_OFFLOADING=y
CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_NFT_FULLCONE=y
# CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_SHORTCUT_FE is not set
# CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_SHORTCUT_FE_CM is not set
# CONFIG_PACKAGE_luci-app-turboacc_INCLUDE_SHORTCUT_FE_DRV is not set
EOF
make defconfig
if ! grep -Eq '^CONFIG_PACKAGE_luci-i18n-kucat-config-zh-cn=(m|y)$' .config; then
    echo "Error: the SDK did not select the KuCat Simplified Chinese package" >&2
    exit 1
fi
make -j"$(nproc)" V=s \
    package/webdav2/compile package/unishare/compile \
    package/luci-app-unishare/compile package/luci-app-turboacc/compile \
    package/luci-app-kucat-config/compile package/luci-app-advanced-uninstall/compile

mkdir -p "$output_dir/unishare" "$output_dir/turboacc" "$output_dir/kucat-config" "$output_dir/advanced-uninstall"
for package in webdav2 unishare luci-app-unishare luci-app-turboacc luci-app-kucat-config luci-i18n-kucat-config-zh-cn luci-app-advanced-uninstall; do
    mapfile -t apks < <(find bin/packages -type f -name "$package-[0-9]*.apk")
    if [[ ${#apks[@]} -ne 1 || ! -s "${apks[0]}" ]]; then
        echo "Error: expected exactly one non-empty APK built for $package" >&2
        exit 1
    fi
    case "$package" in
        luci-app-turboacc) directory=turboacc ;;
        luci-app-kucat-config|luci-i18n-kucat-config-zh-cn) directory=kucat-config ;;
        luci-app-advanced-uninstall) directory=advanced-uninstall ;;
        *) directory=unishare ;;
    esac
    cp -- "${apks[0]}" "$output_dir/$directory/"
done
