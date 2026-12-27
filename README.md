# tvenv-remote

**TV 遥控器（iOS 15+）** —— 用于控制平板 LineageOS PC 上「TV 独立环境」Add-on 的原生 SwiftUI 遥控 App。

- 遥控器：方向键 / 确定 / 返回 / TV 桌面 / 菜单 / 音量±
- TV 桌面：浏览并启动平板 TV 屏上的应用（可选置顶、TV 专属筛选），点按只在 TV 屏启动，不影响平板主屏
- 连接：Bonjour `_tvenv._tcp` 自动发现同 WiFi 下的平板，或手动输入平板 IP；支持状态实时显示

## 下载 IPA

- 在本仓库 **Actions → Build TV Remote IPA → Run workflow** 构建，完成后下载 `TvRemote-IPA` artifact 解压得到 `TvRemote.ipa`
- 或直接用已下载的 [`ipa-download/TvRemote.ipa`](ipa-download/TvRemote.ipa)

用 AltStore / Sideloadly 安装到 iPhone（ad-hoc 签名，7 天有效，可重签）。要求 iOS 15.0 及以上。

## 平板端要求

平板需运行新版 `97-tv-env.img`（已更新 TvDaemon 监听 `0.0.0.0:47890` 并注册 `_tvenv._tcp.`）。
iPhone 与平板在同一 WiFi 下即可连接。

- 直接下载已构建 IPA：https://github.com/ssx-computer/tvenv-remote/raw/main/ipa-download/TvRemote.ipa
