# FlClash Myui vVERSION

基于 [FlClash 官方 BUILD_VERSION](https://github.com/chen08209/FlClash/tree/vBUILD_VERSION) 的个性化定制版本，内核采用 Concord，增强 IP 查询、配置登机牌与图标集、流量统计、网络测速、仪表盘、字体与 Emoji 定制，以及 Android VPN 后台保活与液态玻璃流畅度。

支持 Android、Windows、macOS、Linux，开源、无广告。

## 本次更新

- **内核切换为 Concord**：同步 FlClash 官方 v0.9.6，核心由 Go/Mihomo 切换为 Rust Concord，内核、发布工具链与全平台构建一并更新。
- **官方功能升级**：合入 Prism UI 重构、MITM HTTPS 模块管理、Tailscale、Usage 流量统计、请求路由/时间线、配置导入与订阅保护、代理延迟流式加载、仪表盘内存历史与组件诊断等 v0.9.6 功能。
- **定制功能同步**：保留并同步 IP 查询与风险评估、流量统计、网络测速、配置登机牌与图标集、Qure 圆形国旗、自定义字体与 Emoji、Windows 任务计划程序自启动、液态玻璃与 Android VPN 保活等原有定制。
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
