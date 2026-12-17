# ImmortalWrt x86-64 更新检测与记录

后续收到「检测上游」「检查内置插件更新」时，默认检查下列全部启用项，并在文末追加当次记录。指定范围时只检查指定项。检测不自动合并、换包、推送、触发构建或修改设备。

## 1. 先确定比较范围

在仓库根目录执行。先记下本地提交、工作区差异和 GitHub main 的提交。若三者不一致，注明检测针对哪份配置。上游是 [eallion/openwrt 的 ImageBuilder 分支](https://github.com/eallion/openwrt/tree/ImageBuilder)，可直接用 URL，无需配置 upstream 远端。

```bash
git status -sb
git rev-parse HEAD
git ls-remote origin refs/heads/main
git fetch --no-tags https://github.com/eallion/openwrt.git refs/heads/ImageBuilder &&
  upstream=$(git rev-parse FETCH_HEAD) &&
  git rev-list --left-right --count "HEAD...$upstream" &&
  git log --oneline "HEAD..$upstream" &&
  git diff --stat "HEAD...$upstream"
```

计数左侧是本地独有提交，右侧是上游独有提交。右侧为 0 表示已包含上游历史。若双方都有提交，按共同祖先检查文件差异，尤其是 SSH 公钥、网络默认值、发布权限、第三方包和本地定制。获取失败时不要使用旧的 FETCH_HEAD。

每次重读 [工作流](../.github/workflows/build-x86-64-25.12.yml)、[构建脚本](../x86-64/build.sh)、[默认清单](../shell/router-x86-common.packages) 和 [可选包](../shell/apk-custom-packages.sh)。分别检查 25.12.2 和 SNAPSHOT x86/64 的共享清单、内核差异、CCC 插件和自动依赖。按包名去重，包含主题、中文包、后端、内核模块及预置数据。[分类清单](APK-Packages.md) 方便查阅，实际安装版本优先取同次构建的固件 manifest。新增来源需补入下表。

## 2. 按来源逐项检测

| 对象 | 本仓库基线和检测方式 |
| --- | --- |
| 固件与构建环境 | 查 [稳定版目录](https://downloads.immortalwrt.org/releases/) 和 [x86/64 目标](https://downloads.immortalwrt.org/releases/25.12.2/targets/x86/64/)。分别记录同系列补丁和跨系列升级。核对工作流的 ImageBuilder 标签、SDK 标签及镜像摘要，确认目标架构、内核 ABI 和对应软件源可用。 |
| 官方源全部内置包 | 对照 [x86_64 软件源](https://downloads.immortalwrt.org/releases/25.12.2/packages/x86_64/) 及目标内核包索引。使用同版本 ImageBuilder 的 repositories 和 APK 索引，逐包比较固件 manifest 与候选版本，保留修订号，用 `apk version -t` 判断顺序。分别列出升级、降级、缺包和依赖冲突。无固件清单时仅记录源版本，标记缺少装机基线。 |
| HomeProxy | 对照上游 master 的 push 构件、内置中文翻译及 sing-box 版本。检查 [兼容脚本](../shell/homeproxy-compat.sh) 和 [上游回移补丁](../shell/homeproxy-1.13.patch)。若稳定源已修复，确认生成器使用路由动作 `sniff`、保留 `hijack-dns` 且无旧入站字段，再评估移除补丁。 |
| VUM 高级卸载 | 见下方专项检查。 |
| sirpdboy 预置包 | [本地 8 个 APK](../shell/apk/x86_64/25.12.2/sirpdboy/) 对照 [高级设置](https://github.com/sirpdboy/luci-app-advancedplus/releases/latest)、[网络向导](https://github.com/sirpdboy/luci-app-netwizard/releases/latest)、[Watchdog](https://github.com/sirpdboy/luci-app-watchdog/releases/latest)、[KuCat 主题](https://github.com/sirpdboy/luci-theme-kucat/releases/latest)。检查稳定标签、APK 内部版本、架构和 SHA-256，配套检查 3 个中文包和 watchdog 后端。 |
| SDK 编译的 6 个 APK | 从 [SDK 脚本](../shell/build-router-apks.sh) 提取下表的 4 个源码提交。检查 [导入脚本](../shell/stage-router-apks.sh) 和 [校验清单生成脚本](../shell/router-apk-manifest.sh)。缓存按工作流中的 SDK 摘要及输入文件生成键。缺少产物时记录待编译。SDK 清单仅覆盖这 6 个包。 |
| 第三方商店 | 比较下表 wukongdaily/apk 的 run/x86，检查 iStore、QuickStart、Bandix 中文等实际使用的 APK。按 [解包脚本](../shell/apk-prepare-packages.sh) 核对同名包和版本覆盖。 |
| iStoreOS 固定包 | 从 [9 项清单](../shell/router-x86-25.12.2-istore.sha256) 读取相对路径与 SHA-256。3 个 `all/meta/` 包校验仓库中的 `shell/apk/x86_64/25.12.2/istore-meta/` 副本，其余 6 个校验[下载源](https://repo.istoreos.com/repo-apk/)。另查上游版本与同名包内容。替换元数据包前，用已有 iStore 公钥验证 `all/meta/packages.adb`，核对包元数据和文件摘要，再一并更新 APK 与清单。 |
| PassWall 系列 | 对照 [PassWall](https://github.com/Openwrt-Passwall/openwrt-passwall/releases/latest) 的 25.12+ APK 和 [PassWall2](https://github.com/Openwrt-Passwall/openwrt-passwall2/releases/latest) 的主包和简中包，核对 Release 资产 SHA-256。 |
| OpenClash | LuCI 走官方源。另查 [Meta amd64-v1 压缩包](https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz) 和 [规则发布页](https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest) 的 geoip.dat、geosite.dat。按构建脚本的下载 URL 比较同一层文件的 SHA-256，记录规则标签。动态地址下次构建可能直接变化。 |
| 安装器和 Actions | 比较下表安装器固定提交。核对工作流中各 uses 对应的上游稳定版本、运行环境与权限变更，单列构建工具更新。 |

### 固定提交如何比较

用脚本里的完整 SHA 查询 `https://api.github.com/repos/所有者/仓库/compare/固定SHA...HEAD`。下表短 SHA 仅供定位。默认分支变化或历史分叉时核对实际跟踪分支。记录候选 SHA、提交数及受影响文件。仅文档变化单列，勿据此认定插件已升级。

| 源码 | 固定提交 | 关注范围 |
| --- | --- | --- |
| [CODING-GHOST/luci-ccc](https://github.com/CODING-GHOST/luci-ccc) | 0f71cb8 | 工作流 LUCI_CCC_REF、分区管理与 GitHub 固件更新插件、独立 SDK 打包脚本和 VM 验证 |
| [linkease/nas-packages](https://github.com/linkease/nas-packages) | a3f9f10 | unishare、webdav2 |
| [linkease/nas-packages-luci](https://github.com/linkease/nas-packages-luci) | 4b5cec7 | luci-app-unishare |
| [chenmozhijin/turboacc](https://github.com/chenmozhijin/turboacc) | 530092c | luci-app-turboacc、加速选项与默认关闭策略 |
| [sirpdboy/luci-app-kucat-config](https://github.com/sirpdboy/luci-app-kucat-config) | e51de5e | KuCat 设置及中文包，与 [本地默认配置](../shell/kucat-default.config) 的兼容性 |
| [wukongdaily/apk](https://github.com/wukongdaily/apk) | e287f88 | x86 商店包 |
| [wukongdaily/img-installer](https://github.com/wukongdaily/img-installer) | 361ea61 | ISO 制作与安装脚本 |

### VUM 高级卸载

从 [VUM 下载地址](https://plugin.vumstar.com/download/luci-app-uninstall.apk) 取 APK 到临时目录。用支持 APK v3 的工具读取包名、版本、架构和依赖，计算 SHA-256，与 [仓库 APK](../shell/apk/x86_64/25.12.2/vum/) 和导入脚本中的值三方比较。[版本接口](https://plugin.vumstar.com/download/version.json) 可能仍指向 IPK，不能单凭接口判断降级。

若同版本摘要变化，先列为异常，保留原文件及校验值并复核来源。升级前确认菜单「VUM插件库 → 高级卸载」、分类、Lua 依赖和反馈行为。避免与占用相同页面路径的 luci-app-advanced-uninstall 并装。

### 按条件启用的模块

25.12 分支只用 CUSTOM_PACKAGES 触发以下独立模块。默认清单中的 tailscale、ddns-go 及其已选前端按官方源检查。若显式启用重打包，再查 [Tailscale stable](https://pkgs.tailscale.com/stable/) 和 [DDNS-Go](https://github.com/jeessy2/ddns-go/releases/latest)，核对 amd64 二进制、官方 APK 配套文件和重打包版本。

同样按开关核对 [EasyTier](../shell/easytier.sh)、[Carbon](../shell/carbon.sh)、[Netify](../shell/netify.sh)、[Cloudflared](../shell/cloudflared.sh) 各脚本中的下载源及签名。Docker 管理按 include_docker 判断，SSR Plus 对应的 mihomo 按最终选包判断。停用项记为未启用。

## 3. 记录与复查

按日期倒序追加，保留过去记录。每轮写明日期和时区、比较的提交、启用范围、来源、当前值、候选值、判断和下一步。无变化的同类项可合并，变化或异常逐包列出。首次取得的摘要仅作比较基线。网络失败、限流、缺少 manifest 或无法确认来源时写「待复查」，不要记成「无更新」。

如后续要求升级，固定新来源与摘要，核对依赖和同路径冲突。先检查脚本语法和工作流，再核对构建 manifest、镜像校验值与 VM 菜单。记录验证到哪一步。发布记录不包含私钥、凭据或设备登录信息。

### 2026-12-13（日本时间）HomeProxy 构建修复

25.12 在安装稳定源 APK 后、打包根文件系统前回移 [8583c20](https://github.com/immortalwrt/homeproxy/commit/8583c2000ffe3000930e2894fc2b11a7b8414c0e)。覆盖客户端生成器、默认配置、旧配置迁移和 LuCI 客户端页面。保留稳定源包版本与翻译，不重置节点和订阅。旧版文件摘要不符时停止构建，已修复的版本只检查。手动重装未修复的 APK 会覆盖镜像中的修复。

已用发布版 `2026.12.13-0839-49086457356` 提取的四个文件验证补丁和 LuCI 语法。新镜像启动后仍需用测试节点执行 `sing-box check -c /var/run/homeproxy/sing-box-c.json`，验证 DNS 和实际分流。

### 2026-12-13（日本时间）HomeProxy 专项检查

本地与 GitHub main 均为 [f7a1f22](https://github.com/CODING-GHOST/ImmortalWrt-x86-ImageBuilder/commit/f7a1f2204e9d5ec3973a3e69079aae2d33739eac)，检查前工作区干净。仅核查 25.12.2 x86_64 默认清单中的 HomeProxy 与 sing-box 1.13.14 兼容性。已对照官方 APK 目录、稳定版 packages.adb 和两个主包内的 generate_client.uc。

| 来源 | 主包及中文包版本 | 客户端配置生成脚本 |
| --- | --- | --- |
| [25.12.2 稳定源](https://downloads.immortalwrt.org/releases/25.12.2/packages/x86_64/luci/) | `26.298.29275~c84adb9`，主包与实机一致 | 与 LuCI openwrt-25.12 分支相同，仍生成已移除的入站嗅探字段 |
| [快照源](https://downloads.immortalwrt.org/snapshots/packages/x86_64/luci/) | `26.288.37172~7a64c17` | 与 [HomeProxy master](https://github.com/immortalwrt/homeproxy/tree/fadaa676104f59ff6ace480a780a258d846d0aec) 和 [LuCI master](https://github.com/immortalwrt/luci/commit/7a64c173af917e1166047ec523ee638f1f520069) 一致，已使用路由动作 `sniff` |

[上游 8583c20](https://github.com/immortalwrt/homeproxy/commit/8583c2000ffe3000930e2894fc2b11a7b8414c0e) 于 10 月 2 日移除 sing-box 1.13 不再支持的入站字段。快照版本号较低，稳定源重装无法取得修复。建议下次构建仅回移此变更，验证客户端配置、DNS 和实际分流。未安装快照包，未构建或修改设备。

主包 SHA-256 初次记录，稳定版 `adfadd694f70ca8181cebbef790f239b71d44a34011254b7f6fb6e82a90d2225`，快照版 `7bf9439734d1c010ab56996c2f9d396ed494dae3062e570ae66e877a6da4df8c`。

### 2026-12-13（日本时间）首次记录

检测对象为本地及 GitHub main 的 [4115ed9](https://github.com/CODING-GHOST/ImmortalWrt-x86-ImageBuilder/commit/4115ed9)。本轮仅检查来源与部分文件，未构建或刷机。

| 项目 | 观测结果 | 判断 |
| --- | --- | --- |
| 构建上游 | [6b26252](https://github.com/eallion/openwrt/commit/6b262525fd736d3c6624b3dccc4e696659fc1872)，2026-12-08 增加 Tailscale 模块。本地独有 8，上游独有 0 | 无需同步 |
| ImmortalWrt | 25.12 稳定版目录最高为 25.12.2，与工作流相同 | 同系列未发现新补丁 |
| 6 个固定提交 | 上表 4 个 SDK 来源、商店和安装器的 GitHub 比较结果均为 identical | 无新提交 |
| sirpdboy | 高级设置 v1.8.7、网络向导 v2.1.5、Watchdog v1.0.8、KuCat 主题 v3.3.2 | 发布标签与本地主包版本一致，未逐个比对发布资产 |
| VUM | 仓库和发布站均为 luci-app-uninstall 1.2.7-r1，SHA-256 一致。版本接口显示 1.2.6 IPK | APK 无变化 |
| iStoreOS | 9 个固定包中 7 个 SHA-256 一致。baidudrive-1.0.3.apk 和 baidusdk-1.0.3.apk 两次下载超时 | 待复查这两个摘要及全部候选版本 |
| OpenClash 内核 | clash-linux-amd64-v1.tar.gz 两次下载超时 | 待补充压缩包摘要 |
| OpenClash 规则 | [发布标签 202612122204](https://github.com/Loyalsoldier/v2ray-rules-dat/releases/tag/202612122204)，已取得两个动态下载文件的摘要 | 首次记录 |
| 官方源逐包及构建工具 | 尚无本次固件 manifest，未逐项检查官方源、镜像摘要和 Actions 版本 | 待复查 |

本轮下载文件 SHA-256

```text
da1b9dabee77170f77e40ce9495793b40b826b6382fb021ad5d7a612ebcc4469  luci-app-uninstall-1.2.7-r1.apk
51f2d65dc6427334235b09e1477963c087241d25f0c16bbf9da744d1f4b51013  geoip.dat
eebe2743c40a65d3197f272c853bfd48cde5a4b86fb40f0d6c55ec3ad46b23cb  geosite.dat
```

## 2026-12-15 · iStore 元数据包校验修复

[构建 49465866407](https://github.com/CODING-GHOST/ImmortalWrt-x86-ImageBuilder/actions/runs/49465866407/job/152274033461) 在首个 iStore 包校验时中断。上游于 12 月 14 日更新了 baidudrive、nlbwmon、rtbwmon 三个同名同版本元数据包。用设备已有的 istore.pem 验证了 [索引](https://repo.istoreos.com/repo-apk/all/meta/packages.adb) 签名，核对了三个包的 ADB 元数据摘要、文件大小与 11 个文件的内容摘要。公钥 SHA-256 为 `17d39c124a39a0f0bf54601073ddb3d42bad45b40be9ad28c17e805bee04db08`。

固定三个 APK 副本并更新整包摘要。实际导入测试中，三个本地包和六个在线包均通过校验，模拟损坏包在复制到 packages 前被拒绝。

## 2026-12-17 双内核发布和 APK 更新

两个工作流共用 [安装 ISO 和发布步骤](../.github/workflows/release-x86-64.yml)。K618 沿用 SNAPSHOT 依赖及其 SDK 构建的 PassWall2 26.12.1-1。K612 和 K618 分别从各自的软件源解析依赖，内核模块和 ABI 库随对应目标版本。

K612 的 [固定 APK](../shell/apk/x86_64/25.12.2/proxy/SHA256SUMS) 来自以下构建，按上游资产摘要校验，成品 manifest 再核对版本。

- [HomeProxy master fadaa67](https://github.com/immortalwrt/homeproxy/actions/runs/38713152681) 的 APK 内含简体中文和 8583c20 修复。保留 sing-box 1.13 兼容性检查，避免再安装重复翻译。
- [PassWall 26.12.13-1](https://github.com/Openwrt-Passwall/openwrt-passwall/releases/tag/26.12.13-1) 和 [PassWall2 26.12.1-1](https://github.com/Openwrt-Passwall/openwrt-passwall2/releases/tag/26.12.1-1) 配套简中包。
- OpenClash 0.48.002、VUM、sirpdboy、固定 SDK 源和 wukongdaily/apk 对照上游无版本变化。iStore 的三个同版元数据包重打包后 11 个文件数据块相同，保留原已验签副本，其余六项摘要一致。
