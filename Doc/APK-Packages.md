# ImmortalWrt 25.12.2 x86-64 APK 清单

当前四个 luci-ccc 插件全部集成时，共有 387 个默认显式选包。清单还包含官方基础镜像提供的两个 LuCI 主包和百度网盘依赖 `baidusdk`。luci-ccc 插件随构建时的源码自动增减，实际包和依赖以构建生成的 manifest 为准。Docker 管理插件属于可选项。

[默认包配置](../shell/router-x86-25.12.2.packages) · [ImageBuilder 构建脚本](../x86-64/build.sh) · [第三方来源与版本](Router-ImageBuilder.md)

## 一、带 LuCI 界面的软件包

点击主包可展开关联的语言包、后端程序或商店元数据。Samba 服务列在 `luci-app-samba4` 下，Unishare 也使用它。

### 应用

<details>
<summary><code>luci-app-acme</code> · 自动申请和续期 TLS 证书</summary>

  - `luci-i18n-acme-zh-cn`
  - `acme-acmesh`
  - `acme-acmesh-dnsapi`
  - `acme-common`

</details>

<details>
<summary><code>luci-app-adguardhome</code> · 管理 AdGuard Home DNS 广告和追踪拦截</summary>

  - `adguardhome`

</details>

<details>
<summary><code>luci-app-advanced-reboot</code> · 在支持双固件的设备上选择启动分区并重启</summary>

  - `luci-i18n-advanced-reboot-zh-cn`

</details>

<details>
<summary><code>luci-app-advancedplus</code> · 集中调整路由器的高级设置</summary>

  - `luci-i18n-advancedplus-zh-cn`

</details>

<details>
<summary><code>luci-app-appfilter</code> · 按应用类别或设备限制网络访问</summary>

  - `luci-i18n-appfilter-zh-cn`
  - `appfilter`
  - `kmod-oaf`

</details>

<details>
<summary><code>luci-app-arpbind</code> · 配置 IP 与 MAC 地址绑定</summary>

  - `luci-i18n-arpbind-zh-cn`

</details>

<details>
<summary><code>luci-app-autoreboot</code> · 设置路由器定时重启</summary>

  - `luci-i18n-autoreboot-zh-cn`

</details>

<details>
<summary><code>luci-app-baidudrive</code> · 管理百度网盘服务</summary>

  - `luci-i18n-baidudrive-zh-cn`
  - `app-meta-baidudrive`
  - `baidudrive`
  - `baidusdk`

</details>

<details>
<summary><code>luci-app-bandix</code> · 实时查看局域网设备的流量和带宽使用情况</summary>

  - `luci-i18n-bandix-zh-cn`
  - `bandix`

</details>

<details>
<summary><code>luci-app-banip</code> · 按 IP 地址列表拦截网络流量</summary>

  - `luci-i18n-banip-zh-cn`
  - `banip`

</details>

- `luci-app-btop` · 实时查看 CPU、内存、多网卡、多磁盘和进程树

<details>
<summary><code>luci-app-cifs-mount</code> · 挂载远程 SMB/CIFS 共享目录</summary>

  - `luci-i18n-cifs-mount-zh-cn`

</details>

<details>
<summary><code>luci-app-commands</code> · 配置并运行预设的自定义命令</summary>

  - `luci-i18n-commands-zh-cn`

</details>

<details>
<summary><code>luci-app-ddns</code> · 将变化的公网 IP 同步到 DDNS 服务商</summary>

  - `luci-i18n-ddns-zh-cn`
  - `ddns-scripts`
  - `ddns-scripts-services`

</details>

<details>
<summary><code>luci-app-ddns-go</code> · 配置 DDNS-GO 动态域名解析</summary>

  - `luci-i18n-ddns-go-zh-cn`
  - `ddns-go`

</details>

<details>
<summary><code>luci-app-diskman</code> · 查看和管理磁盘、分区及挂载</summary>

  - `luci-i18n-diskman-zh-cn`

</details>

<details>
<summary><code>luci-app-filemanager</code> · 在网页中浏览、上传和管理文件</summary>

  - `luci-i18n-filemanager-zh-cn`

</details>

<details>
<summary><code>luci-app-firewall</code> · 管理防火墙区域、通信规则和端口转发</summary>

  - `luci-i18n-firewall-zh-cn`

</details>

<details>
<summary><code>luci-app-frpc</code> · 配置 FRP 客户端，将内网服务映射到远端</summary>

  - `luci-i18n-frpc-zh-cn`
  - `frpc`

</details>

- `luci-app-github-sysupgrade` · 检查 GitHub 固件更新并校验镜像

<details>
<summary><code>luci-app-hd-idle</code> · 设置空闲硬盘的自动休眠时间</summary>

  - `luci-i18n-hd-idle-zh-cn`
  - `hd-idle`

</details>

<details>
<summary><code>luci-app-homeproxy</code> · 配置基于 sing-box 的代理和流量分流</summary>

  - 上游 HomeProxy APK 内置简体中文翻译。

</details>

<details>
<summary><code>luci-app-ipsec-vpnd</code> · 配置基于 strongSwan 的 IPsec VPN 服务</summary>

  - `luci-i18n-ipsec-vpnd-zh-cn`
  - `kmod-ipsec`
  - `kmod-ipsec4`
  - `kmod-ipsec6`
  - `strongswan`
  - `strongswan-charon`
  - `strongswan-ipsec`
  - `strongswan-minimal`
  - `strongswan-mod-aes`
  - `strongswan-mod-gmp`
  - `strongswan-mod-hmac`
  - `strongswan-mod-kernel-libipsec`
  - `strongswan-mod-kernel-netlink`
  - `strongswan-mod-mgf1`
  - `strongswan-mod-openssl`
  - `strongswan-mod-pubkey`
  - `strongswan-mod-random`
  - `strongswan-mod-sha1`
  - `strongswan-mod-socket-default`
  - `strongswan-mod-stroke`
  - `strongswan-mod-updown`
  - `strongswan-mod-x509`
  - `strongswan-mod-xauth-generic`
  - `strongswan-mod-xcbc`

</details>

<details>
<summary><code>luci-app-irqbalance</code> · 配置硬件中断在多个 CPU 核心之间的负载均衡</summary>

  - `luci-i18n-irqbalance-zh-cn`
  - `irqbalance`

</details>

<details>
<summary><code>luci-app-kucat-config</code> · 调整酷猫主题的配色、壁纸和菜单</summary>

  - `luci-i18n-kucat-config-zh-cn`

</details>

<details>
<summary><code>luci-app-minidlna</code> · 通过 DLNA 向局域网设备共享媒体</summary>

  - `luci-i18n-minidlna-zh-cn`
  - `minidlna`

</details>

<details>
<summary><code>luci-app-netwizard</code> · 通过向导配置路由器网络</summary>

  - `luci-i18n-netwizard-zh-cn`

</details>

<details>
<summary><code>luci-app-nlbwmon</code> · 按设备统计网络流量用量</summary>

  - `luci-i18n-nlbwmon-zh-cn`
  - `app-meta-nlbwmon`
  - `nlbwmon`

</details>

<details>
<summary><code>luci-app-oled</code> · 配置路由器的 OLED 状态显示屏</summary>

  - `luci-i18n-oled-zh-cn`

</details>

- `luci-app-openclash` · 管理 Clash 内核、代理订阅和分流规则

<details>
<summary><code>luci-app-package-manager</code> · 在网页中搜索、安装和卸载软件包</summary>

  - `luci-i18n-package-manager-zh-cn`

</details>

<details>
<summary><code>luci-app-partexp</code> · 扩展固件使用的存储分区</summary>

  - `luci-i18n-partexp-zh-cn`

</details>

- `luci-app-partition-manager` · 调整数据分区，为固件升级预留空间

<details>
<summary><code>luci-app-passwall</code> · 管理代理节点、订阅和分流规则</summary>

  - `luci-i18n-passwall-zh-cn`

</details>

- `luci-app-passwall2` · 在 PassWall 2 中管理代理节点和分流规则
  - `luci-i18n-passwall2-zh-cn`

<details>
<summary><code>luci-app-quickstart</code> · 通过快速入门页面完成常用配置</summary>

  - `luci-i18n-quickstart-zh-cn`
  - `quickstart`

</details>

<details>
<summary><code>luci-app-ramfree</code> · 查看内存占用并释放可回收缓存</summary>

  - `luci-i18n-ramfree-zh-cn`

</details>

<details>
<summary><code>luci-app-rtbwmon</code> · 查看实时网络带宽和设备流量</summary>

  - `luci-i18n-rtbwmon-zh-cn`
  - `app-meta-rtbwmon`

</details>

<details>
<summary><code>luci-app-rtp2httpd</code> · 将 RTP/UDP 组播流转成 HTTP 流，供 IPTV 客户端播放</summary>

  - `luci-i18n-rtp2httpd-zh-cn`
  - `rtp2httpd`

</details>

<details>
<summary><code>luci-app-samba4</code> · 配置局域网 SMB 文件共享</summary>

  - `luci-i18n-samba4-zh-cn`
  - `samba4-libs`
  - `samba4-server`

</details>

<details>
<summary><code>luci-app-statistics</code> · 收集并绘制系统和网络指标的历史趋势</summary>

  - `luci-i18n-statistics-zh-cn`
  - `collectd`
  - `collectd-mod-cpu`
  - `collectd-mod-interface`
  - `collectd-mod-iwinfo`
  - `collectd-mod-load`
  - `collectd-mod-memory`
  - `collectd-mod-network`
  - `collectd-mod-rrdtool`
  - `rrdtool1`

</details>

- `luci-app-store` · 通过 iStore 图形界面安装和管理插件

- `luci-app-strongswan-manager` · 管理 IPsec 服务、账号和在线连接

<details>
<summary><code>luci-app-taskplan</code> · 按计划运行任务或脚本</summary>

  - `luci-i18n-taskplan-zh-cn`

</details>

<details>
<summary><code>luci-app-timewol</code> · 按设定时间唤醒局域网设备</summary>

  - `luci-i18n-timewol-zh-cn`

</details>

<details>
<summary><code>luci-app-ttyd</code> · 在浏览器中使用路由器终端</summary>

  - `luci-i18n-ttyd-zh-cn`
  - `ttyd`

</details>

- `luci-app-turboacc` · 配置流量卸载、FullCone NAT 和 BBR 等加速功能

- `luci-app-uninstall` · VUM插件库 → 高级卸载，按分类查看和批量卸载软件包

<details>
<summary><code>luci-app-unishare</code> · 统一管理 SMB 和 WebDAV 文件共享</summary>

  - `unishare`
  - `webdav2`

</details>

<details>
<summary><code>luci-app-usb-printer</code> · 将 USB 打印机共享到局域网</summary>

  - `luci-i18n-usb-printer-zh-cn`
  - `kmod-usb-printer`
  - `p910nd`

</details>

<details>
<summary><code>luci-app-vlmcsd</code> · 管理局域网中的 KMS 服务</summary>

  - `luci-i18n-vlmcsd-zh-cn`
  - `vlmcsd`

</details>

<details>
<summary><code>luci-app-watchdog</code> · 监测网络或服务状态并按规则执行恢复操作</summary>

  - `luci-i18n-watchdog-zh-cn`
  - `watchdog`

</details>

<details>
<summary><code>luci-app-wol</code> · 手动发送 Wake-on-LAN 唤醒数据包</summary>

  - `luci-i18n-wol-zh-cn`
  - `etherwake`

</details>

<details>
<summary><code>luci-app-zerotier</code> · 管理 ZeroTier 虚拟组网</summary>

  - `luci-i18n-zerotier-zh-cn`
  - `zerotier`

</details>

### 页面模块

<details>
<summary><code>luci-mod-dashboard</code> · 在仪表盘集中查看系统和网络状态</summary>

  - `luci-i18n-dashboard-zh-cn`

</details>

### 主题

- `luci-theme-argon` · Argon 界面主题

- `luci-theme-kucat` · 酷猫界面主题

## 二、其他 APK

### 内核模块与驱动

- `kmod-acpi-video`
- `kmod-amazon-ena`
- `kmod-amd-xgbe`
- `kmod-asn1-decoder`
- `kmod-backlight`
- `kmod-bnx2`
- `kmod-crypto-acompress`
- `kmod-crypto-authenc`
- `kmod-crypto-blake2b`
- `kmod-crypto-cbc`
- `kmod-crypto-ccm`
- `kmod-crypto-cmac`
- `kmod-crypto-ctr`
- `kmod-crypto-deflate`
- `kmod-crypto-des`
- `kmod-crypto-echainiv`
- `kmod-crypto-geniv`
- `kmod-crypto-md5`
- `kmod-crypto-seqiv`
- `kmod-crypto-sha256`
- `kmod-crypto-xxhash`
- `kmod-dma-buf`
- `kmod-dnsresolver`
- `kmod-drm`
- `kmod-drm-buddy`
- `kmod-drm-display-helper`
- `kmod-drm-exec`
- `kmod-drm-i915`
- `kmod-drm-kms-helper`
- `kmod-drm-suballoc-helper`
- `kmod-drm-ttm`
- `kmod-drm-ttm-helper`
- `kmod-dwmac-intel`
- `kmod-fb`
- `kmod-fb-cfb-copyarea`
- `kmod-fb-cfb-fillrect`
- `kmod-fb-cfb-imgblt`
- `kmod-fb-sys-fops`
- `kmod-fb-sys-ram`
- `kmod-forcedeth`
- `kmod-fs-btrfs`
- `kmod-fs-cifs`
- `kmod-fs-msdos`
- `kmod-fs-netfs`
- `kmod-fs-smbfs-common`
- `kmod-inet-diag`
- `kmod-ip6tables`
- `kmod-ipt-conntrack`
- `kmod-ipt-core`
- `kmod-ipt-ipsec`
- `kmod-ipt-offload`
- `kmod-iptunnel4`
- `kmod-iptunnel6`
- `kmod-lib-lzo`
- `kmod-lib-raid6`
- `kmod-lib-textsearch`
- `kmod-lib-xor`
- `kmod-lib-xxhash`
- `kmod-lib-zlib-deflate`
- `kmod-lib-zlib-inflate`
- `kmod-lib-zstd`
- `kmod-loop`
- `kmod-md-mod`
- `kmod-md-raid0`
- `kmod-md-raid1`
- `kmod-md-raid10`
- `kmod-netlink-diag`
- `kmod-nf-ipt`
- `kmod-nf-ipt6`
- `kmod-nf-nathelper-extra`
- `kmod-nf-socket`
- `kmod-nf-tproxy`
- `kmod-nft-socket`
- `kmod-nft-tproxy`
- `kmod-nls-cp932`
- `kmod-nls-cp936`
- `kmod-nls-cp950`
- `kmod-nls-ucs2-utils`
- `kmod-oid-registry`
- `kmod-pcs-xpcs`
- `kmod-sound-core`
- `kmod-stmmac-core`
- `kmod-tcp-bbr`
- `kmod-tg3`
- `kmod-tun`

### 服务、工具与公共库

- `alsa-lib`
- `atftp`
- `attr`
- `avahi-dbus-daemon`
- `bash`
- `bc`
- `blkid`
- `bnx2-firmware`
- `btop`
- `btrfs-progs`
- `bzip2`
- `chinadns-ng`
- `conntrack`
- `coreutils`
- `coreutils-base64`
- `coreutils-nohup`
- `coreutils-stty`
- `curl`
- `dbus`
- `dns2socks`
- `dropbear`
- `dosfstools`
- `exfat-fsck`
- `exfat-mkfs`
- `f2fs-tools`
- `f2fsck`
- `fdk-aac`
- `ffmpeg`
- `geoview`
- `haproxy`
- `htop`
- `hysteria`
- `i2c-tools`
- `iftop`
- `ip-full`
- `ip6tables-zz-legacy`
- `ipt2socks`
- `iptables-mod-ipsec`
- `iptables-zz-legacy`
- `iw`
- `lame-lib`
- `lftp`
- `losetup`
- `lsblk`
- `lua`
- `luci-compat`
- `luci-lib-base`
- `luci-lib-chartjs`
- `luci-lib-ip`
- `luci-lib-ipkg`
- `luci-lib-jsonc`
- `luci-lib-nixio`
- `luci-lib-taskd`
- `luci-lib-xterm`
- `luci-lua-runtime`
- `mdadm`
- `microsocks`
- `mount-utils`
- `mtr-json`
- `net-tools-route`
- `openssh-client`
- `openssh-server`
- `openssh-sftp-client`
- `openssh-sftp-server`
- `openssl-util`
- `parted`
- `python3`
- `python3-asyncio`
- `python3-base`
- `python3-codecs`
- `python3-ctypes`
- `python3-dbm`
- `python3-decimal`
- `python3-email`
- `python3-light`
- `python3-logging`
- `python3-lzma`
- `python3-multiprocessing`
- `python3-ncurses`
- `python3-openssl`
- `python3-pkg-resources`
- `python3-pydoc`
- `python3-readline`
- `python3-sqlite3`
- `python3-unittest`
- `python3-urllib`
- `python3-uuid`
- `python3-xml`
- `resize2fs`
- `resolveip`
- `ruby`
- `ruby-bigdecimal`
- `ruby-date`
- `ruby-digest`
- `ruby-enc`
- `ruby-pstore`
- `ruby-psych`
- `ruby-stringio`
- `ruby-yaml`
- `script-utils`
- `shadow-common`
- `shadow-useradd`
- `shadow-utils`
- `shadowsocks-rust-sslocal`
- `shadowsocks-rust-ssserver`
- `simple-obfs-client`
- `sing-box`
- `smartd`
- `smartmontools`
- `socat`
- `ss`
- `tailscale`
- `tar`
- `taskd`
- `tcping`
- `telnet-bsd`
- `ucode-mod-digest`
- `ucode-mod-lua`
- `unzip`
- `v2ray-geoip`
- `v2ray-geosite`
- `v2ray-plugin`
- `wget-ssl`
- `xray-core`
- `xtables-legacy`
- `xz`
- `xz-utils`
- `zoneinfo-africa`
- `zoneinfo-all`
- `zoneinfo-america`
- `zoneinfo-asia`
- `zoneinfo-atlantic`
- `zoneinfo-australia-nz`
- `zoneinfo-core`
- `zoneinfo-europe`
- `zoneinfo-indian`
- `zoneinfo-pacific`
- `zoneinfo-poles`

合计 382 项，关联包按主包归档。
