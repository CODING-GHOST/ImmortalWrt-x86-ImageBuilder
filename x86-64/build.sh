#!/bin/bash
# 初始化可选开关，除非显式传入 yes 否则一律关闭
PROFILE="${PROFILE:-2048}"
EFI_MIB="${EFI_MIB:-32}"
[[ "$EFI_MIB" =~ ^[1-9][0-9]{1,3}$ && "$PROFILE" =~ ^[1-9][0-9]{2,4}$ ]] &&
    (( EFI_MIB >= 32 && EFI_MIB <= 1024 && PROFILE >= 512 && PROFILE <= 32768 )) || exit 1
[ "${INCLUDE_DOCKER:-no}" = "yes" ] || INCLUDE_DOCKER="no"
[ "${ENABLE_PPPOE:-no}" = "yes" ] || ENABLE_PPPOE="no"

# 加载公共构建辅助与 GitHub Actions 诊断函数
if [ -f shell/module-common.sh ]; then
    source shell/module-common.sh
fi

# 初始化第三方包变量，确保未显式开启时为空
CUSTOM_PACKAGES=""

# 检测版本系统（25.12 引入了 apk 包管理器与 Linux 6.12，24.10 使用传统 opkg）
IS_2410=0
target=${ROUTER_TARGET:-K612}
if [[ $target == K618 ]]; then
    grep -q '^CONFIG_LINUX_6_18=y$' .config || grep -Eq '^KERNEL_PATCHVER[[:space:]]*:?=[[:space:]]*6\.18$' target/linux/x86/Makefile || exit 1
elif ! command -v apk >/dev/null 2>&1 && ! grep -q "CONFIG_LINUX_6_12=y" .config 2>/dev/null; then
    IS_2410=1
fi

if [ "$IS_2410" -eq 1 ]; then
    if [ -f shell/custom-packages.sh ]; then
        source shell/custom-packages.sh
    fi
else
    if [ -f shell/apk-custom-packages.sh ]; then
        source shell/apk-custom-packages.sh
    fi
fi
if [ -f shell/switch_repository.sh ]; then
    source shell/switch_repository.sh
fi

echo "第三方软件包: $CUSTOM_PACKAGES"
LOGFILE="/tmp/uci-defaults-log.txt"
echo "Starting 99-custom.sh at $(date)" >> $LOGFILE
echo "编译固件大小为: $PROFILE MB"
echo "Include Docker: $INCLUDE_DOCKER"

if [[ "$IS_2410" -eq 1 && -z "${CUSTOM_PACKAGES// }" ]]; then
    echo "未选择任何第三方软件包"
else
    mkdir -p extra-packages
    if [ "$IS_2410" -eq 1 ]; then
        echo "正在同步 24.10 第三方 IPK 软件仓库..."
        if ! git clone --depth=1 https://github.com/wukongdaily/store.git /tmp/store-repo; then
            gha_error "x86-64/build.sh" "第三方 IPK 仓库克隆失败" "无法克隆 https://github.com/wukongdaily/store.git，请检查 GitHub 连通性"
            exit 1
        fi
        cp -r /tmp/store-repo/run/x86/* /home/build/immortalwrt/extra-packages/
        echo "文件已拷贝至 extra-packages，开始解压整理 IPK..."
        sh shell/prepare-packages.sh || { gha_error "x86-64/build.sh" "IPK 整理失败" "shell/prepare-packages.sh 执行失败"; exit 1; }
    else
        if ! bash shell/import-store.sh "$target" || ! bash shell/stage-router-apks.sh; then
            gha_error "x86-64/build.sh" "$target APK 导入失败" "请检查第三方源、校验结果与 SDK APK 产物"
            exit 1
        fi
    fi
    ls -lah packages/
fi

# 输出调试信息
echo "$(date '+%Y-%m-%d %H:%M:%S') - 开始构建固件..."

# ============= ImmortalWrt 仓库内的插件 =============
if [[ "$IS_2410" -eq 1 ]]; then
    PACKAGES=""
    PACKAGES="$PACKAGES bind-dig"
    PACKAGES="$PACKAGES curl"
    PACKAGES="$PACKAGES irqbalance"
    PACKAGES="$PACKAGES nlbwmon"

    PACKAGES="$PACKAGES luci-app-autoreboot luci-i18n-autoreboot-zh-cn"
    PACKAGES="$PACKAGES luci-app-homeproxy luci-i18n-homeproxy-zh-cn"
    PACKAGES="$PACKAGES luci-app-netdata luci-i18n-netdata-zh-cn"
    PACKAGES="$PACKAGES luci-app-nlbwmon luci-i18n-nlbwmon-zh-cn"
    PACKAGES="$PACKAGES luci-app-tailscale-community luci-i18n-tailscale-community-zh-cn tailscale"
    PACKAGES="$PACKAGES luci-app-uhttpd luci-i18n-uhttpd-zh-cn"
    PACKAGES="$PACKAGES luci-app-vlmcsd luci-i18n-vlmcsd-zh-cn"
    PACKAGES="$PACKAGES luci-app-wol luci-i18n-wol-zh-cn"

    # Git
    PACKAGES="$PACKAGES git git-http"
    # TCP BBR
    PACKAGES="$PACKAGES kmod-tcp-bbr"
    # 默认中文与包管理
    PACKAGES="$PACKAGES luci-i18n-firewall-zh-cn"
    PACKAGES="$PACKAGES luci-i18n-package-manager-zh-cn"
    # ACME
    # PACKAGES="$PACKAGES acme acme-acmesh acme-acmesh-dnsapi luci-app-acme luci-i18n-acme-zh-cn"
    # 打印机组件
    # PACKAGES="$PACKAGES avahi-dbus-daemon dbus kmod-usb-printer p910nd usbutils"
    # 增加几个必备组件 方便用户安装 iStore
    PACKAGES="$PACKAGES fdisk cfdisk"
    PACKAGES="$PACKAGES script-utils"
    disabled_services="sshd"
else
    required=$(bash shell/router-packages.sh "$target" shell/apk/partition-manager/plugins.list "$INCLUDE_DOCKER") || exit 1
    PACKAGES=${required//$'\n'/ }
    disabled_services="sshd turboacc"
fi

if [[ $IS_2410 == 1 ]]; then
    PACKAGES="$PACKAGES dropbear openssh-server openssh-sftp-server openssh-client openssh-sftp-client"
    if [[ $INCLUDE_DOCKER == yes ]]; then PACKAGES="$PACKAGES luci-i18n-dockerman-zh-cn"; fi
fi

# 合并第三方插件
PACKAGES="$PACKAGES $CUSTOM_PACKAGES"

# APK 配置只在显式追加时触发上游重打包模块。
MODULE_PACKAGES="$CUSTOM_PACKAGES"
if [[ "$IS_2410" -eq 1 ]]; then
    MODULE_PACKAGES="$PACKAGES"
fi

# EasyTier 模块
if echo "$MODULE_PACKAGES" | grep -q "luci-app-easytier"; then
    if [ -f shell/easytier.sh ]; then
        bash shell/easytier.sh || exit 1
    fi
fi

# Carbon 主题模块
if echo "$MODULE_PACKAGES" | grep -q "luci-theme-carbon"; then
    if [ -f shell/carbon.sh ]; then
        bash shell/carbon.sh || exit 1
    fi
fi

# Netify Agent v5 模块
if echo "$MODULE_PACKAGES" | grep -q "netify"; then
    if [ -f shell/netify.sh ]; then
        bash shell/netify.sh || exit 1
    fi
fi

# Cloudflared 模块
if echo "$MODULE_PACKAGES" | grep -q "cloudflared"; then
    if [ -f shell/cloudflared.sh ]; then
        bash shell/cloudflared.sh || exit 1
    fi
fi

# DDNS-GO 模块
if echo "$MODULE_PACKAGES" | grep -q "ddns-go"; then
    if [ -f shell/ddns-go.sh ]; then
        bash shell/ddns-go.sh || exit 1
    fi
fi

# Tailscale 模块（用上游最新静态二进制重打包，替代 feed 中的旧版本）
if [[ " $MODULE_PACKAGES " == *" tailscale "* || " $MODULE_PACKAGES " == *" luci-app-tailscale-community "* ]]; then
    if [ -f shell/tailscale.sh ]; then
        bash shell/tailscale.sh || exit 1
    fi
fi

# Resolve SNAPSHOT packages against the same repositories used by the image.
if [[ $target == K618 ]]; then
    make manifest PROFILE=generic PACKAGES="$PACKAGES" > "$SNAPSHOT_WORK/resolved.manifest" || exit 1
    while read -r line; do
        grep -Fxq "$line" "$SNAPSHOT_WORK/resolved.manifest" || { echo "::error::未解析到 $line"; exit 1; }
    done < "$SNAPSHOT_WORK/libraries"
fi

# OpenClash 的 LuCI 包来自官方 feed，内核与地理规则在构建时预置。
if [[ "$IS_2410" -eq 0 && " $PACKAGES " == *" luci-app-openclash "* ]]; then
    openclash_dir=files/etc/openclash
    meta_url=https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz
    geo_url=https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download
    if ! mkdir -p "$openclash_dir/core" ||
        ! http_fetch_to_file "$meta_url" /tmp/openclash-meta.tar.gz ||
        ! tar -xOzf /tmp/openclash-meta.tar.gz clash > "$openclash_dir/core/clash_meta" ||
        ! test -s "$openclash_dir/core/clash_meta" ||
        ! chmod +x "$openclash_dir/core/clash_meta" ||
        ! http_fetch_to_file "$geo_url/geoip.dat" "$openclash_dir/GeoIP.dat" ||
        ! http_fetch_to_file "$geo_url/geosite.dat" "$openclash_dir/GeoSite.dat"; then
        gha_error "x86-64/build.sh" "OpenClash 资源导入失败" "${LAST_HTTP_REASON:-请检查内核压缩包与 GeoIP/GeoSite 下载}"
        exit 1
    fi
    rm -f /tmp/openclash-meta.tar.gz
fi

# 复用 OpenClash 本轮下载的 Loyalsoldier 数据，未选 OpenClash 时单独下载。
if [[ "$IS_2410" -eq 0 && " $PACKAGES " == *" luci-app-passwall2 "* ]]; then
    if [[ " $PACKAGES " == *" luci-app-openclash "* ]]; then
        export PASSWALL2_GEO="$PWD/files/etc/openclash"
    else
        export PASSWALL2_GEO="$PWD/tmp/passwall2-geo"
        geo_url=https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download
        mkdir -p "$PASSWALL2_GEO" &&
            http_fetch_to_file "$geo_url/geoip.dat" "$PASSWALL2_GEO/GeoIP.dat" &&
            http_fetch_to_file "$geo_url/geosite.dat" "$PASSWALL2_GEO/GeoSite.dat" || exit 1
    fi
    export PASSWALL2_CHECKED="$PWD/tmp/passwall2-checked"
    mkdir -p "$PWD/tmp" || exit 1
    rm -f "$PASSWALL2_CHECKED" || exit 1
fi

# 若构建 ssr-plus 则补充 mihomo 内核
if echo "$PACKAGES" | grep -q "luci-app-ssr-plus"; then
    echo "已选择 luci-app-ssr-plus，正在下载 mihomo 内核..."
    mkdir -p files/usr/bin
    MIHOMO_URL="https://github.com/MetaCubeX/mihomo/releases/download/v1.19.24/mihomo-linux-amd64-compatible-v1.19.24.gz"
    if ! http_fetch_to_file "$MIHOMO_URL" /tmp/mihomo.gz || ! gzip -dc /tmp/mihomo.gz > files/usr/bin/mihomo || [ ! -s files/usr/bin/mihomo ]; then
        rm -f /tmp/mihomo.gz
        gha_error "x86-64/build.sh" "Mihomo 内核下载或解压失败" "${LAST_HTTP_REASON:-无法生成有效的 files/usr/bin/mihomo}"
        exit 1
    fi
    rm -f /tmp/mihomo.gz
    chmod +x files/usr/bin/mihomo
    echo "已下载 mihomo 内核"
fi

# 构建镜像
echo "$(date '+%Y-%m-%d %H:%M:%S') - Building image with the following packages:"
echo "$PACKAGES"

# 两个 APK 目标必须同时包含保护程序、验证插件和 LuCI 确认页。
if [[ "$IS_2410" -eq 0 ]]; then
    [[ -x files/usr/sbin/router-gpt && -x files/usr/libexec/rpcd/router.upgrade &&
       -s files/www/luci-static/resources/view/system/flash.js && -s files/lib/upgrade/platform.sh ]] ||
       { echo '请先在 Linux x86-64 构建机运行 python3 tools/build_guard.py' >&2; exit 1; }
fi
# 在两个 APK 目标的包 安装后、根文件系统打包前修复 HomeProxy。
if [[ "$IS_2410" -eq 0 && " $PACKAGES " == *" luci-app-homeproxy "* ]]; then
    hp_tmp=$(mktemp -d) || exit 1
    trap 'rm -f "$hp_tmp/checked"; rmdir "$hp_tmp"' EXIT
    export HOMEPROXY_CHECKED="$hp_tmp/checked"
fi
# 在 APK 安装后修复看门狗的 fw4 封禁逻辑。
if [[ "$IS_2410" -eq 0 && " $PACKAGES " == *" watchdog "* ]]; then
    export WATCHDOG_CHECKED="$PWD/tmp/watchdog-checked"
    mkdir -p "$PWD/tmp" && rm -f "$WATCHDOG_CHECKED" || exit 1
fi
if ! bash shell/make-image.sh CONFIG_TARGET_KERNEL_PARTSIZE="$EFI_MIB" PROFILE="generic" PACKAGES="$PACKAGES" FILES="$PWD/files" ROOTFS_PARTSIZE="$PROFILE" DISABLED_SERVICES="$disabled_services"; then
    gha_error "x86-64/build.sh" "ImageBuilder 构建镜像失败" "make image 返回非零状态，请查看上方软件包依赖、软件源连通性或磁盘空间日志"
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: Build failed!"
    exit 1
fi

if [[ -n "${PASSWALL2_CHECKED:-}" && ! -f "$PASSWALL2_CHECKED" ]]; then
    echo 'PassWall 2 默认规则检查未执行' >&2
    exit 1
fi
if [[ -n "${hp_tmp:-}" && ! -f "$hp_tmp/checked" ]]; then
    echo 'HomeProxy 构建检查未执行，请核对 ImageBuilder 的 prepare_rootfs 目标' >&2
    exit 1
fi
if [[ -n "${WATCHDOG_CHECKED:-}" && ! -f "$WATCHDOG_CHECKED" ]]; then
    echo '看门狗构建补丁未执行，请核对 ImageBuilder 的 prepare_rootfs 目标' >&2
    exit 1
fi
echo "$(date '+%Y-%m-%d %H:%M:%S') - Build completed successfully."
