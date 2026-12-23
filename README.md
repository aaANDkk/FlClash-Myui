# FlClash Myui

基于 [FlClash 官方 0.9.7](https://github.com/chen08209/FlClash/tree/v0.9.7) 的个性化定制版本，内核采用 Concord，增强 IP 查询、配置登机牌与图标集、流量统计、网络测速、仪表盘、字体与 Emoji 定制，以及 Android VPN 后台保活与液态玻璃流畅度。

支持 Android、Windows、macOS、Linux，开源、无广告。

## 下载

[下载最新版本](https://github.com/aaANDkk/FlClash-Myui/releases/latest) · [全部版本](https://github.com/aaANDkk/FlClash-Myui/releases)

| 平台 | 安装包 |
| --- | --- |
| Android | [ARM64](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-android-arm64.apk) · [ARMv7](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-android-armv7.apk) · [x86_64](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-android-amd64.apk) |
| Windows x64 | [EXE 安装版](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-windows-amd64-setup.exe) · [ZIP 便携版](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-windows-amd64-portable.zip) |
| Windows ARM64 | [EXE 安装版](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-windows-arm64-setup.exe) · [ZIP 便携版](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-windows-arm64-portable.zip) |
| macOS | [Apple Silicon](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-macos-arm64.dmg) · [Intel](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-macos-amd64.dmg) |
| Linux x64 | [AppImage](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-linux-amd64.AppImage) · [DEB](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-linux-amd64.deb) · [RPM](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-linux-amd64.rpm) |
| Linux ARM64 | [AppImage](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-linux-arm64.AppImage) · [DEB](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-linux-arm64.deb) · [RPM](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-linux-arm64.rpm) |

选择与你的设备架构对应的安装包。[SHA-256 校验文件](https://github.com/aaANDkk/FlClash-Myui/releases/download/v0.9.7/FlClash-0.9.7-SHA256SUMS)

## 0.9.7 更新

- **同步上游 FlClash v0.9.7 与 Concord 内核**：合入上游 v0.9.7 与 Concord `75f4014f` 全部更新（Prism UI 同步、配置页下拉刷新与顶栏「配置资源」入口、工具页新分组与独立 MITM 证书页、MITM 模块出口映射与路由排除、Tailscale 入站端口映射、Android 自定义 VPN 地址与 Fake-IP 冲突检测、用量图表动画升级、编辑器快捷键与输入法组字修复等）。
- **3D 国旗球无缝翻转与国旗更新**：基于官方 3D 球翻转适配本地 Qure 圆形国旗（同步最新 `Qure_Style_SVG` 圆形国旗，`tw` 采用 `Circle_China_Taiwan(1)`），球面纹理烘焙完整 3dp 莫兰迪渐变圆环、色彩滤镜与居中阴影，消除翻转起跳与落位跳变。
- **侧边栏重组、小部件与界面精调**：横屏左侧边栏新增「IP 查询」「流量统计」「网速测试」（顺序：请求 → IP 查询 → 流量统计 → 网速测试 → 日志 → 工具），横屏工具页顶部仅保留「资源」，横竖屏均隐藏独立 DNS 查询入口（统一在请求页内切换）；流量统计小部件同步官方新版胶囊与柱图样式并保留桌面数值/按压对齐；内存信息小部件恢复桌面「分布 / 趋势」样式切换；修复主题页顶部预览自定义字体显示、以及 Windows 小横屏请求页底部切条与「热点主机」吸顶直角露边。
- **全平台构建**：继续提供 Android（ARM64 / ARMv7 / x86_64）、Windows（x64 / ARM64）、macOS（Apple Silicon / Intel）、Linux（x64 / ARM64）全平台安装包。

## Myui 定制功能

### 独立 IP 查询与风险评估

- **独立「IP 查询」页面**：横屏位于左侧边栏「IP 查询」、竖屏位于工具页顶部；默认自动检测并展示当前「出站 IP 地址」，支持输入任意公网 IPv4 / IPv6（自动提取端口）即时查询，提供一键切回出站 IP 与隐藏 IP 隐私保护；首载与二次搜索加载动画严格居中于屏幕正中央，路由转场落定后再触发探测与渲染，搭配 `ip_cache.dat` 内存缓存，进入页面丝滑无掉帧。
- **横竖屏自适应与登机牌归属卡**：横屏顶部并排展示欺诈值与命中标记（右侧三组命中标记保持原始固定尺寸单行展示，窗口收窄时优先压缩左卡，且欺诈值「类型」去除左侧圆点对齐左边缘），下方归属信息卡片采用带上下半圆缺口的竖虚线分隔国家/地区与运营商、ASN、主机名，撕口中线始终与上方双卡缝隙严格垂直对齐；竖屏采用流式纵向卡片。
- **双源并发与全局联动**：Scamalytics 与 IPLocate.io 双源并行查询、自动重试（最多 3 次）与 30 天本地持久化缓存；请求详情与 DNS 查询结果中的公网 IP 支持直接点击弹出 IP 风险与归属详情。

### 配置页双卡布局、动效、秒切防死锁与自定义图标

- **竖屏登机牌与横屏 50:50 独立双卡**：竖屏保留带水平撕口缺口的登机牌卡片与右上角主操作/`⋯` 液态玻璃菜单，并支持下拉刷新全部订阅；横屏拆分为两张严格等宽 `50:50` 独立超椭圆卡片（与下方 2 列卡片中轴贯通），右侧操作卡采用统一 `8dp` 横缝、`14dp` 纵缝的同缝阶梯双排网格（远程 `3+6`、本地 YAML `2+4`、自定义 `2:1+3`）；顶部栏新增「配置资源」入口；远程订阅、本地 YAML 与自定义三种配置统一顶部卡片高度，并按当前主题动态派生三类专属强调色（主色 / 补色 / 第三强调色）。
- **空间换位 FLIP 升格切卡动效与秒切防死锁**：在「其他配置」中切换配置时，横竖屏均采用纯 GPU `380ms` 空间换位 FLIP 动画（自动遵守系统减少动态效果设置）；搭配 `250ms` 单槽合并防抖、切页/启动 VPN 零等待 Flush，以及 Concord 内核的配置切换协调与旧配置探测即时取消机制，避免从不通网配置切换时内核读写锁竞争导致的卡顿问题。
- **自定义配置图标、订阅直连更新与内置图标集**：远程、本地 YAML 与自定义配置分别配备专属默认矢量图标，支持点击主卡图标或配置菜单为任意配置单独绑定自定义图标；URL 订阅编辑页新增「通过直连更新」开关，支持内核运行时穿透 TUN / VPN 直连拉取订阅；应用内置 [Qure-Style-SVG](https://github.com/aaANDkk/Qure_Style_SVG) 图标集（标注「内置」，长按支持同步更新与跳转项目地址）。

### 本地流量统计与网络测速

- **本地流量统计**：总览卡片采用 20 刻度分段圆环展示下载与上传占比，底部灰块集中呈现跨设备休眠累计运行时长（剥离单调时钟防止深睡漏计，标题采用实测字形基线对齐）及代理/直连分流明细；支持按 **3 / 6 / 12 个自然月**保留数据，按时间范围查看域名、进程、节点、配置和规则的流量与请求排行。
- **Speedtest by Ookla 网络测速**：支持指定出站节点与测速服务器，实时展示赛博仪表盘、下载/上传双通道波形、阶段进度、延迟、抖动、负载延迟与响应性指标，支持测速设置与历史记录管理。
- **统一灰色底轨**。配置用量、流量统计与网速测试的灰色底轨使用同一套主题色。IP 欺诈值使用绿、琥珀、红渐变刻度。

### 动态流体关于页、字体与液态玻璃

- **关于页 Miuix 视觉与转场精调**：移植流动色彩高斯模糊背景着色器，采用 `96dp` 无框三条杠 SVG Logo 与 `FlClash` 标题同源实时变色，搭配毛玻璃卡片呈现项目信息与致谢；着色器在进入「工具」页且转场动画完全静止后空闲预热，路由过渡期间暂停背景 Ticker 并延后毛玻璃采样，且消除了页面下滑时的顶部回跳。
- **自定义字体与双风格 Emoji**：支持导入多款 `.ttf` / `.otf` 字体，预览、切换、导出和删除并跨重启持久化；Emoji 支持 Twemoji 与内置 OpenMoji 两种风格，节点名称、国旗与编辑器同步生效；内置等宽字体更换为 Maple Mono（常规与粗体）。
- **液态玻璃帧率与桌面抽屉优化**：为页面底板建立独立 `RepaintBoundary` 图层，减少菜单展开时的背景重绘；开启液态玻璃时，底栏淡入与滑动切页全程复用离屏页面快照直至过渡结束，消除切页闪烁并修正 RTL 位移；关闭液态玻璃时还原官方底栏底板并保留不透明彩色选中滑块；Windows 首页在右侧抽屉滑入、滑出与拖拽期间自动冻结桌面首页 GPU 快照、隔离流量卡片外框重绘，并将侧边抽屉改为纯 GPU 平移与首帧防吞帧，保留实体连续曲率圆角的同时显著提升抽屉流畅度。

### 首页小部件与代理页增强

- **状态卡片 Qure 圆形国旗 SVG、3D 球体无缝翻转与莫兰迪双色描边**：内置 265 枚圆形矢量国旗（主体同步 `Qure_Style_SVG` 圆形渐变矢量图集，`tw` 采用 `Circle_China_Taiwan(1)`），还原国旗通透亮度并改用干净的 `3dp` 莫兰迪双色实心描边；切换出口国家时采用 3D 球体翻转动画，球面纹理完整烘焙渐变圆环、色彩滤镜与居中阴影，起跳与落位零跳变；点击刷新时外框纯顺时针丝滑形变为四叶草旋转探测，且双色渐变全程锁定屏幕空间角度无闪现跳变；IP 下方采用 `13dp` 细线定位图标（实测字形墨水中心基线对齐）+ 国家/地区名（中文环境内置 264 地区官方国名与特色加长国名，英文环境保持原始英文名；点击 IP 或下方地名均可打开 IP 质量详情，悬浮提示完整地区与城市）；底部「运行时长」与「欺诈值」等高顶对齐，欺诈值采用语义色分值 + 同基线 ` / 100` 与细描边空心等级胶囊。
- **首页小部件重排**：网络速度采用手机双栏上下分向柱状图、电脑独立上传与下载双卡；「当前配置」小部件（火箭图标）展示订阅用量或配置统计；策略组小部件保留 `0.9.3` 分层 5 图标并移除宽度比例上限，保持原尺寸完整显示；服务状态新增经典蓝鸟 Twitter 检测且宽屏支持 4 列；流量统计小部件同步官方 `v0.9.7` 新版「今日」胶囊与柱图比例并保留桌面数值/按压对齐；桌面与横屏内存信息恢复「分布 / 趋势」样式切换并保留数值对齐与按压行为。
- **原生矢量图标精修**：按 `prism_ui` 原生矢量规范重绘「服务状态」极简开弧雷达图标与「备份与恢复」云端勾选图标；部分界面图标采用 Fluent 风格。
- **代理页双段拼装铭牌、高精度倍率识别、图标样式与缓存加固**：代理节点卡片及首页策略组弹出面板采用**无描边双段拼装铭牌**（左段协议严格贴左对齐、右段无缝拼接五档语义色倍率尾帽，默认 `1x`、免费/公益 `0x`；底栏协议/倍率/延迟统一 `11sp` 与光学中线对齐并防淡入裁切），内置面向全网主流机场模板的结构化倍率识别与标题清洗引擎（兼容多写法、下划线/连字符、繁简与 Emoji 乘号、四级置信度消歧、重复标签联动清理、竖线/中点结构保真、严密防误杀及订阅信息/公告行识别；请求、连接、流量统计等其他界面保留原始节点名）；宽松卡片的嵌套策略组将当前选中节点独立上移至底栏上方并同步淡化文字与 Emoji，底栏统一为左短胶囊 + 右对齐延迟；右上角菜单支持切换策略组图标风格（填充 / 朴素 / 隐藏），支持通过正则表达式自上而下为策略组自动匹配自定义图标（支持拖拽排序与批量管理）；支持嵌套策略组图片图标，列表组标题下显示「分组类型 · 当前节点」；远程图标持久化至应用数据目录、设置 7 天最低有效下限并在回前台时异步预热，强制刷新支持 `jsDelivr` 自动 Purge、GitHub Raw 回源与单条失败隔离；外部资源中代理提供者排在规则集前，无到期时间时同时显示节点数与「长期有效」。

### Android 后台保活与系统体验

- **Android VPN 保活与防崩溃根治**：重开应用时若原生 VPN 已在运行则直接无感接管启动时间与状态，不再重复执行配置重载或重启网卡；原生 `VpnService` / `ProxyService` 升级为 `startService` + `START_STICKY` 粘性前台服务，防止主界面被后台清理断开绑定时连带销毁 VPN；为 `establish()`（300ms 延迟重试）与 `protect(fd)`（5 次重试）增加瞬时容错，并在收到延迟停止回调时双向复核 `isRunRequested` 运行意图；同时在 Android 端移除 Drift 常驻后台子 Isolate，彻底根治系统回收主界面释放 Vulkan 设备后延迟析构 `VkFramebuffer` 引发崩溃连带断 VPN 的问题，完整保留 120Hz Impeller Vulkan 与液态玻璃效果。
- **桌面端与多语言细节**：Windows 开机自启动改为任务计划程序（高权限静默注册、自动清理旧注册表项与卸载同步清理）；电脑首页新增亮屏锁按钮并记忆开关状态；Windows 单色托盘未运行时随任务栏深浅色自动切换黑白图标；Windows 采用连续曲率圆角与自适应宽度侧边栏；GeoIP、ASN、GeoSite 默认改用 `bett-rules` 下载源；语言精简为简体中文、英语、日语、韩语和俄语（适配官方 `gen-l10n` 并自动规范简体中文中英文间距）。

## 致谢与许可

感谢 [FlClash](https://github.com/chen08209/FlClash)、[Concord](https://github.com/concord-net/concord) 及原项目所有贡献者。

特别致敬 [Bettbox](https://github.com/appshubcc/Bettbox)：IP 查询与欺诈值、流量统计、网络测速、单订阅直连更新及 Windows 任务计划程序自启动等功能借鉴并改编自 Bettbox，界面与交互已适配 FlClash 的整体设计。

本项目遵循 [GPL-3.0](LICENSE) 协议。Maple Mono、Twemoji、OpenMoji 等资源保留各自的开源许可与署名。
