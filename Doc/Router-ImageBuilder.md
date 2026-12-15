# ImmortalWrt 25.12.2 x86-64 ImageBuilder

25.12.2 工作流优先核对仓库 `shell/apk/x86_64/25.12.2/` 中的 SDK 编译 APK 与 `router-apks.sha256`。校验通过时直接用于打包，否则依次尝试恢复 Actions 缓存和使用 SDK 编译。拿到有效 APK 后，`main` 上的工作流会自动提交这 6 个 APK 和校验清单。清单包含 SDK 镜像摘要、编译输入指纹及各包的 SHA-256。

[APK 归档脚本](../shell/archive-router-apks.sh) 每次获取最新 main，在临时 Git 索引中仅提交这 7 个文件，原工作区继续使用启动构建时的代码。若其他提交抢先推送，等待 2、4、8 秒后分别重试，每次重新核对 SDK 输入。远端内容相同则直接完成。SDK 输入变化或远端归档被其他提交改写时停止推送，不强制覆盖。

推送未完成时，到本次 Actions 运行页的 Artifacts 下载 `router-apks-25.12.2-运行ID-尝试序号`，保留 30 天。下次从最新 main 发起构建会优先尝试已有缓存。

固件构建成功后继续生成 ISO。四个附件上传并验证后才比较本次提交和最新 main 的构建文件。构建输入一致时发布正式版并标为 Latest，仅文档更新或 SDK APK 自动归档不影响判断。若构建输入已变化，或本次从其他分支发起，仍发布完整的 Pre-release，保留实际构建提交和分区表，原 Latest 不变。获取或比较远端失败时保留草稿，重试发布任务即可。

GitHub Actions 的 `build-x86-64-immortalwrt-25.12` 工作流使用 `immortalwrt/imagebuilder:x86-64-openwrt-25.12.2`，输出 EFI 磁盘镜像、安装器 ISO 及各自的 SHA-256。默认根分区为 2048 MB，Docker 管理插件可以在手动触发时开启。[官方 ImageBuilder、内核与板型文件](https://downloads.immortalwrt.org/releases/25.12.2/targets/x86/64/)

## PassWall 2 首次安装分流

25.12 构建在 APK 安装后通过 [默认规则脚本](../shell/passwall2-defaults.sh) 和 [域名及 IP 清单](../shell/passwall2-matches.conf) 更新插件的 `0_default_config` 模板。首次安装保持关闭。参考 VM 的分流设置，未命中规则的流量默认直连。未打包任何个人节点或订阅。

启用前，在「基本设置 → 主要」选择预置分流节点 `rulenode`，将各代理组的 Example 替换为已导入的实际节点，或直接编辑 Example 节点。保持默认出口为直连。只修改默认出口不会替换各组的 Example。

| 按优先级从上到下排列 | 预置分流节点的出口 |
| --- | --- |
| DirectGame、ProxyGame | Steam 下载 CDN、指定 IP 段和国内游戏直连。Steam 商店、社区、云服务与其余游戏分类走代理 |
| Direct | localhost、Apple、微软、部分游戏下载和国内 DNS 直连 |
| GooglePlay、Netflix、OpenAI | 代理 |
| Proxy | 指定的 Telegram 和公共 DNS 地址走代理，含 IPv6 |
| Google、GitHub、Telegram | 保留原有分类，走代理 |
| Microsoft | 默认关闭，可手动选择出口 |
| GFW、China | `geosite:gfw` 走代理，随后按 `geosite:cn`、`geoip:cn` 直连 |
| QUIC、UDP | 默认关闭，分别匹配 UDP 443 和所有 UDP |
| Iran、Russia_Block、Russia | 保留上游定义，默认关闭 |

在「规则管理 → Direct → 域名」每行写一条，例如 `domain:example.org` 匹配根域名及子域名，`full:api.example.org` 仅匹配指定主机。不要填协议、端口或路径。清空所有匹配条件前先关闭对应规则。保留配置升级时，已有 `/etc/config/passwall2` 不自动合并这些规则，避免修改原有优先级、节点和策略。

构建时将 Loyalsoldier 的 GeoSite、GeoIP 放入 `/usr/share/v2ray/`，与 OpenClash 共用本次下载结果。使用目标系统的 geoview 逐项转换预置分类，缺失分类或转换失败会中止构建。首次启动无需联网下载规则库。

## 发布说明中的分区表

每次打包时，[镜像校验工具](../tools/check_image.py) 从本次发布的 EFI 镜像读取 GPT 和 FAT 分配表。通过校验后，Actions 运行摘要和 GitHub Release 会显示相同的分区表，列出各分区的起止扇区、扇区数、容量和 EFI 剩余空间。表中不包含目标设备已有的 NAS 分区。更改 EFI 或根分区大小后无需手动修改发布说明。

## LuCI 插件 APK

25.12 工作流默认检出 [CODING-GHOST/luci-ccc](https://github.com/CODING-GHOST/luci-ccc) 的 `main`，以本次检出的提交号、架构和 SDK 摘要区分 APK 缓存。重现指定版本时可将 `LUCI_CCC_REF` 改成支持 `--list` 的完整提交号。发布说明记录实际提交和插件清单。

工作流用 `bash build-apk.sh --list` 获取全部插件。按以下顺序[获取 APK](../shell/resolve-luci-ccc.sh)，不会触发另一个仓库的 Actions。

1. 验证 ImageBuilder 缓存中的包名、完整提交号、SDK 和每个 APK 的 SHA-256。
2. 缓存不可用时，从 [luci-ccc Releases](https://github.com/CODING-GHOST/luci-ccc/releases) 下载 `apk-<40 位提交号>` 的 SHA256SUMS 和 APK。仅使用当前提交的附件，避免混用不同版本。
3. Release 尚未发布、下载失败或校验不符时，用当前检出的源码和 SDK 补编未通过的包。旧版源码没有发布工具时直接使用 SDK。

临时包、`plugins.list` 和 SHA256SUMS 位于 `shell/apk/partition-manager/`，不参加六包归档。每个插件必须有且仅有一个通过校验的 APK。构建摘要和发布说明标明 Cache、Release、SDK 或 Release+SDK。EFI 镜像与安装 ISO 使用同一套插件。

## 安装器 ISO

工作流先保存固件镜像，再用该镜像生成安装器。两个构建任务各自保存镜像和 SHA-256 到 Actions Artifacts。最后由 `publish` 任务统一上传四个附件到同一份草稿。核对标签、构建提交、附件数量、大小和 GitHub 端 SHA-256 后才公开发布。标签包含工作流运行 ID，避免同一分钟内的构建相互覆盖。

发布失败时，在 Actions 选择「Re-run failed jobs」复用本次构建产物。若已经生成草稿，重试时会按同一标签补齐附件。不要手动提前发布草稿。已公开的不可变 Release 无法补传文件，旧工作流出错时需要在最新 main 上发起新构建。

安装器使用固定版本的 [wukongdaily/img-installer](https://github.com/wukongdaily/img-installer/tree/361ea6138094a2417e62edd01f73fa1160e93e01)，沿用 [BuildImmoWrt 的安装器流程](https://github.com/CODING-GHOST/BuildImmoWrt/blob/3ca489dcbcc477b15c433c5c7f337c233580b857/.github/workflows/build-iso-25.12.x.yml#L141-L185)。

挂载 ISO 启动 Debian Live 后，在控制台输入 `ddd`，选 `Install Custom OpenWrt`，再选择目标硬盘。确认后会覆盖整块目标硬盘。安装完成后卸载 ISO，从硬盘重启。`ddd` 位于安装器的 `/usr/bin/ddd`。[安装器脚本](https://github.com/wukongdaily/img-installer/blob/361ea6138094a2417e62edd01f73fa1160e93e01/supportFiles/custom/ddd)

## 首次启动

以下网络和 SSH 默认值用于全新安装。从 24.10.5 保留 PPPoE、SSH 公钥及 AdGuardHome YAML 时，请按 [升级说明](upgrade.md) 制作迁移包。EFI 启动分区已改为 32 MiB。

- 默认主机名为 `CCC-IMWrt`。保留设置升级时会沿用已自定义的主机名。
- 默认主题为 KuCat，预置旧路由器使用的深色模式、绿色配色、字号和壁纸。默认设置随 KuCat 设置 APK 安装，可在「系统 → KuCat 设置」调整。[默认主题配置](../shell/kucat-default.config)
- LuCI 地址为 `http://10.10.10.10/`，LAN 网段为 `10.10.10.0/24`。新装后在 LuCI 设置 root 密码，并通过 **系统 → 管理权 → SSH 密钥** 添加公钥。Dropbear 默认监听所有接口的 TCP 22222，仅接受公钥，可用 `ssh -p 22222 root@10.10.10.10` 登录。公网可达性取决于防火墙规则。
- 多网口按 Linux 接口索引（`ifindex`）从小到大排序。第一个有线接口作为 WAN，其余有线接口加入 `br-lan`。通常第一个是 `eth0`，实际插口编号以设备枚举为准。
- 单网口时，`eth0.10`（802.1Q VLAN 10）作为 WAN，`eth0` 的无标签流量进入 LAN。连接管理型交换机时，将路由器所接端口的 VLAN 10 配为 tagged，LAN 配为 untagged。
- WAN 和 WAN6 分别使用 DHCP 和 DHCPv6。防火墙的 WAN 区域默认拒绝发往路由器本机的入站连接，并保留用于 DHCP 和必要 ICMP 的规则。[OpenWrt 网络配置参考](https://openwrt.org/docs/guide-user/network/network_configuration)

## 默认软件包与来源

[按 LuCI 界面和其他 APK 分类的清单](APK-Packages.md)

[包清单](../shell/router-x86-25.12.2.packages) 包含旧路由器 25.12.2 ISO 迁移的 358 项，以及 KuCat 设置、中文包和高级卸载。[构建脚本](../x86-64/build.sh) 同时加入原方案的基础组件、iStore、QuickStart 和 Unishare，再加入 OpenSSH 服务端及客户端组件。默认启用 Dropbear，禁用 OpenSSH 服务端（sshd）和 Turbo ACC 的开机服务。可在 [可选包脚本](../shell/apk-custom-packages.sh) 继续追加软件包。[BuildImmoWrt 原始清单、盘点与版本](https://github.com/CODING-GHOST/BuildImmoWrt/blob/3ca489dcbcc477b15c433c5c7f337c233580b857/Doc/Router-Packages.md)

| 来源 | 在本镜像中的用途 |
| --- | --- |
| [eallion/openwrt ImageBuilder](https://github.com/eallion/openwrt/tree/ImageBuilder) | 本仓库的原始构建工作流和可选模块。 |
| [ImmortalWrt 25.12.2 官方 x86_64 源](https://downloads.immortalwrt.org/releases/25.12.2/packages/x86_64/) | 系统包、LuCI、Tailscale 命令行、Samba、OpenClash LuCI APK 等。 |
| [wukongdaily 第三方商店说明](https://github.com/wukongdaily/store/blob/master/README.md) · [25.12 APK 固定提交](https://github.com/wukongdaily/apk/tree/e287f885d30c76dac82d18ef7565147e6140a541/run/x86) | 构建时解包仓库的 x86 APK，提供 iStore、QuickStart 和 Bandix 中文等。 |
| [iStoreOS APK 源](https://repo.istoreos.com/repo-apk/) | 共 9 个 APK。3 个同版本可能重新打包的 [商店元数据包](../shell/apk/x86_64/25.12.2/istore-meta/) 随仓库保存，其余 6 个在线下载。全部通过 [SHA-256 清单](../shell/router-x86-25.12.2-istore.sha256) 校验后才导入。 |
| [sirpdboy 高级设置 v1.8.7](https://github.com/sirpdboy/luci-app-advancedplus/releases/tag/v1.8.7) · [网络设置向导 v2.1.5](https://github.com/sirpdboy/luci-app-netwizard/releases/tag/v2.1.5) · [Watchdog v1.0.8](https://github.com/sirpdboy/luci-app-watchdog/releases/tag/v1.0.8) · [酷猫主题 v3.3.2](https://github.com/sirpdboy/luci-theme-kucat/releases/tag/v3.3.2) | 已保存在本仓库的 [8 个 APK](../shell/apk/x86_64/25.12.2/sirpdboy/)。 |
| [sirpdboy KuCat 设置 v2.2.1](https://github.com/sirpdboy/luci-app-kucat-config/tree/e51de5e4f9c98c234777c26948ff454a2ae3dc99) | 用 25.12.2 SDK 编译设置工具及简体中文 APK。在 LuCI 的「系统 → KuCat 设置」调整配色、壁纸和菜单。 |
| [LinkEase nas-packages-luci 4b5cec7](https://github.com/linkease/nas-packages-luci/tree/4b5cec731597b60b9644635ca72983655d2aa58f) · [LinkEase nas-packages a3f9f10](https://github.com/linkease/nas-packages/tree/a3f9f1053732101739fcd832f98f8c999f9e7476) | Actions 用 25.12.2 SDK 编译 `luci-app-unishare`、`unishare`、`webdav2`。 |
| [chenmozhijin/turboacc 530092c](https://github.com/chenmozhijin/turboacc/tree/530092c532839efb96e9f328d34dbf3adff4b557) | SDK 编译 `luci-app-turboacc`，保留 Flow Offload、FullCone 和 BBR 选项，默认关闭加速，未选 Shortcut-FE。 |
| [OpenClash Meta amd64 v1 内核](https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz) · [GeoIP](https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat) · [GeoSite](https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat) | 跟随上游下载地址，构建时预置到 `/etc/openclash/`。 |

Actions 先用 [SDK 脚本](../shell/build-router-apks.sh) 生成六个 APK，然后交给 [APK 导入脚本](../shell/stage-router-apks.sh) 与 ImageBuilder。首次出包时应核对构建 manifest 中的三个 Unishare 包、`samba4-server`、Turbo ACC、OpenClash 和 iStore，以及首次开机的网口、LuCI 和 SSH。

旧路由器安装的 `luci-app-uninstall` 1.2.0 可在第三方商店找到同版 IPK，其包元数据和后端均依赖 `opkg`。[旧版分发文件](https://github.com/wukongdaily/store/blob/7d68c85c1236d9482b867737eaff425d224b2e79/run/x86/luci-app-uninstall-v1.2.0.run)

25.12.2 使用 [VUM 发布站](https://plugin.vumstar.com/download/luci-app-uninstall.apk) 提供的 [luci-app-uninstall 1.2.7-r1](../shell/apk/x86_64/25.12.2/vum/luci-app-uninstall-1.2.7-r1.apk)。构建时从仓库读取原版 APK，校验 SHA-256 后导入。升级时需同步更新文件名和 [导入脚本](../shell/stage-router-apks.sh) 中的校验值。

首次启动后，在「VUM插件库 → 高级卸载」核对插件分类和已安装版本。插件提供图标和卸载问题反馈功能，提交反馈会向 `tb.vumstar.com` 发送数据。
