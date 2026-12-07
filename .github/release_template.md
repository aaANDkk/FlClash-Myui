# FlClash Myui vVERSION

基于 [FlClash 官方 BUILD_VERSION](https://github.com/chen08209/FlClash/tree/vBUILD_VERSION) 的个性化定制版本，增强 IP 查询、配置登机牌与图标集、流量统计、网络测速、仪表盘、字体与 Emoji 定制，以及 Android VPN 后台保活与液态玻璃流畅度。

支持 Android、Windows、macOS、Linux，开源、无广告。

## 本次更新

- **代理页无描边双段拼装铭牌、高精度倍率引擎与宽松卡布局精修**：代理节点卡片及首页策略组弹出面板将协议名与倍率融合为**无描边双段拼装铭牌**（左段协议严格贴左对齐、右段五档语义色倍率尾帽，底栏协议/倍率/延迟统一 `11sp` 与光学中线对齐并防延迟淡入裁切）；升级面向全网主流机场模板的倍率识别与标题清洗引擎（兼容多写法/下划线/繁简/Emoji 乘号/零宽字符、四级置信度消歧与线路编号防误杀、结构化拦截订阅信息与维护公告行）；宽松卡片嵌套策略组将当前选中节点独立上移并同步淡化显示，彻底告别括号拼接超长胶囊；请求、连接与流量统计仍保留原始节点名。
- **订阅直连更新**：URL 订阅编辑页新增「通过直连更新」开关，内核运行时经直连通道穿透 TUN / VPN 拉取订阅，无缝兼容既有数据库备份。
- **状态卡片国旗升级与动画修复**：内置国旗全面替换为 Qure 圆形矢量 SVG（校正香港紫荆花居中），还原通透亮度并改用干净的 `3dp` 莫兰迪双色实心描边，同时修复四叶草形变结束瞬间描边渐变跳变变色的问题。
- **Windows 自启动与图标刷新加固**：Windows 开机自启动改为任务计划程序（对齐 Bettbox，自动清理旧注册表项与卸载残留）；强化图标强制刷新，支持 `jsDelivr` 自动 Purge 与 GitHub Raw 回源及单条失败隔离；修复桌面端关于页更新设置行距偏窄问题。
- 连接与 DNS 查询集中到「请求」页，继续提供配置登机牌、独立 IP 查询、流量统计、网络测速、自定义字体与关于页更新频道设置（macOS 支持应用内更新），并恢复内置 GeoSite 数据与损坏缓存自动修复。

## 下载

[下载最新版本](https://github.com/aaANDkk/FlClash-Myui/releases/latest) · [全部版本](https://github.com/aaANDkk/FlClash-Myui/releases)

| 平台 | 安装包 |
| --- | --- |
| Android | <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-android-arm64.apk">ARM64</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-android-armv7.apk">ARMv7</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-android-amd64.apk">x86_64</a> |
| Windows x64 | <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-windows-amd64-setup.exe">EXE 安装版</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-windows-amd64-portable.zip">ZIP 便携版</a> |
| Windows ARM64 | <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-windows-arm64-setup.exe">EXE 安装版</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-windows-arm64-portable.zip">ZIP 便携版</a> |
| macOS | <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-macos-arm64.dmg">Apple Silicon</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-macos-amd64.dmg">Intel</a> |
| Linux x64 | <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-linux-amd64.AppImage">AppImage</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-linux-amd64.deb">DEB</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-linux-amd64.rpm">RPM</a> |
| Linux ARM64 | <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-linux-arm64.AppImage">AppImage</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-linux-arm64.deb">DEB</a> · <a href="https://github.com/aaANDkk/FlClash-Myui/releases/download/TAG/FlClash-VERSION-linux-arm64.rpm">RPM</a> |

请按设备架构下载，校验文件为 `FlClash-VERSION-SHA256SUMS`。

## 致谢与许可

感谢 [FlClash](https://github.com/chen08209/FlClash)、[mihomo](https://github.com/MetaCubeX/mihomo) 及原项目所有贡献者。

特别致敬 [Bettbox](https://github.com/appshubcc/Bettbox)：IP 查询与欺诈值、流量统计、网络测速、单订阅直连更新及 Windows 任务计划程序自启动等功能借鉴并改编自 Bettbox。

本项目遵循 [GPL-3.0](https://github.com/aaANDkk/FlClash-Myui/blob/Myui/LICENSE) 协议。Maple Mono、Twemoji、OpenMoji 等资源保留各自的开源许可与署名。
