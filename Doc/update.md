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

每次重读 [工作流](../.github/workflows/build-x86-64-25.12.yml)、[构建脚本](../x86-64/build.sh)、[默认清单](../shell/router-x86-25.12.2.packages) 和 [可选包](../shell/apk-custom-packages.sh)。当前为 25.12.2、x86/64、APK，默认清单 361 项，另有脚本追加项和自动依赖。按包名去重，包含主题、中文包、后端、内核模块及预置数据。[分类清单](APK-Packages.md) 方便查阅，实际安装版本优先取同次构建的固件 manifest。新增来源需补入下表。

## 2. 按来源逐项检测

| 对象 | 本仓库基线和检测方式 |
| --- | --- |
| 固件与构建环境 | 查 [稳定版目录](https://downloads.immortalwrt.org/releases/) 和 [x86/64 目标](https://downloads.immortalwrt.org/releases/25.12.2/targets/x86/64/)。分别记录同系列补丁和跨系列升级。核对工作流的 ImageBuilder 标签、SDK 标签及镜像摘要，确认目标架构、内核 ABI 和对应软件源可用。 |
| 官方源全部内置包 | 对照 [x86_64 软件源](https://downloads.immortalwrt.org/releases/25.12.2/packages/x86_64/) 及目标内核包索引。使用同版本 ImageBuilder 的 repositories 和 APK 索引，逐包比较固件 manifest 与候选版本，保留修订号，用 `apk version -t` 判断顺序。分别列出升级、降级、缺包和依赖冲突。无固件清单时仅记录源版本，标记缺少装机基线。 |
| VUM 高级卸载 | 见下方专项检查。 |
| sirpdboy 预置包 | [本地 8 个 APK](../shell/apk/x86_64/25.12.2/sirpdboy/) 对照 [高级设置](https://github.com/sirpdboy/luci-app-advancedplus/releases/latest)、[网络向导](https://github.com/sirpdboy/luci-app-netwizard/releases/latest)、[Watchdog](https://github.com/sirpdboy/luci-app-watchdog/releases/latest)、[KuCat 主题](https://github.com/sirpdboy/luci-theme-kucat/releases/latest)。检查稳定标签、APK 内部版本、架构和 SHA-256，配套检查 3 个中文包和 watchdog 后端。 |
| SDK 编译的 6 个 APK | 从 [SDK 脚本](../shell/build-router-apks.sh) 提取下表的 4 个源码提交。检查 [导入脚本](../shell/stage-router-apks.sh) 和 [校验清单生成脚本](../shell/router-apk-manifest.sh)。缓存按工作流中的 SDK 摘要及输入文件生成键。缺少产物时记录待编译。SDK 清单仅覆盖这 6 个包。 |
| 第三方商店 | 比较下表 wukongdaily/apk 的 run/x86，检查 iStore、QuickStart、Bandix 中文等实际使用的 APK。按 [解包脚本](../shell/apk-prepare-packages.sh) 核对同名包和版本覆盖。 |
| iStoreOS 固定包 | 从 [9 项清单](../shell/router-x86-25.12.2-istore.sha256) 读取相对路径与 SHA-256。逐项校验 [下载源](https://repo.istoreos.com/repo-apk/) 的文件，另查同目录或索引中的更新版本。包括百度网盘、baidusdk、rtbwmon、中文包及商店元数据。旧文件校验通过只能证明内容未变。 |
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
