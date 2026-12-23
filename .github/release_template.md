# FlClash Myui vVERSION

基于 [FlClash 官方 BUILD_VERSION](https://github.com/chen08209/FlClash/tree/vBUILD_VERSION) 的个性化定制版本，内核采用 Concord，增强 IP 查询、配置登机牌与图标集、流量统计、网络测速、仪表盘、字体与 Emoji 定制，以及 Android VPN 后台保活与液态玻璃流畅度。

支持 Android、Windows、macOS、Linux，开源、无广告。

## 本次更新

- **同步上游 FlClash v0.9.7 与 Concord 内核**：合入上游 v0.9.7 与 Concord `75f4014f` 全部更新（Prism UI 同步、配置页下拉刷新与顶栏「配置资源」入口、工具页新分组与独立 MITM 证书页、MITM 模块出口映射与路由排除、Tailscale 入站端口映射、Android 自定义 VPN 地址与 Fake-IP 冲突检测、用量图表动画升级、编辑器快捷键与输入法组字修复等）。
- **3D 国旗球无缝翻转与国旗更新**：基于官方 3D 球翻转适配本地 Qure 圆形国旗（同步最新 `Qure_Style_SVG` 圆形国旗，`tw` 采用 `Circle_China_Taiwan(1)`），球面纹理烘焙完整 3dp 莫兰迪渐变圆环、色彩滤镜与居中阴影，消除翻转起跳与落位跳变。
- **侧边栏重组、小部件与界面精调**：横屏左侧边栏新增「IP 查询」「流量统计」「网速测试」（顺序：请求 → IP 查询 → 流量统计 → 网速测试 → 日志 → 工具），横屏工具页顶部仅保留「资源」，横竖屏均隐藏独立 DNS 查询入口（统一在请求页内切换）；流量统计小部件同步官方新版胶囊与柱图样式并保留桌面数值/按压对齐；内存信息小部件恢复桌面「分布 / 趋势」样式切换；修复主题页顶部预览自定义字体显示、以及 Windows 小横屏请求页底部切条与「热点主机」吸顶直角露边。
- **全平台构建**：公开版继续提供 Android（ARM64 / ARMv7 / x86_64）、Windows（x64 / ARM64）、macOS（Apple Silicon / Intel）、Linux（x64 / ARM64）安装包。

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

感谢 [FlClash](https://github.com/chen08209/FlClash)、[Concord](https://github.com/concord-net/concord) 及原项目所有贡献者。

特别致敬 [Bettbox](https://github.com/appshubcc/Bettbox)：IP 查询与欺诈值、流量统计、网络测速、单订阅直连更新及 Windows 任务计划程序自启动等功能借鉴并改编自 Bettbox。

本项目遵循 [GPL-3.0](https://github.com/aaANDkk/FlClash-Myui/blob/Myui/LICENSE) 协议。Maple Mono、Twemoji、OpenMoji 等资源保留各自的开源许可与署名。
