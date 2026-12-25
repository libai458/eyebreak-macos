# EyeBreak

轻量、原生的 macOS 菜单栏护眼监控与休息提醒应用（对标 **Eye Monitor**），**无需付费 Apple 开发者账号、无需每 7 天重签**，通过 **内置局域网服务（iPhone PWA 实时同步）+ Bark 锁屏推送** 实现 Mac ↔ iPhone 双端联动。

## 核心功能

### macOS 端（原生 Swift + AppKit / SwiftUI / Charts / Network.framework）
- **智能活动监测**：通过 `CGEventSource` 检测键鼠空闲时长（无需辅助功能/输入监控权限），自动累加与消减疲劳值；锁屏/休眠自动恢复疲劳。
- **动态竖条菜单栏图标**：实时显示疲劳进度与颜色变化（青绿 → 琥珀 → 红色），支持可选倒计时文字与快捷控制弹窗。
- **多显示器全屏休息遮罩**：同时覆盖所有外接显示器与全屏空间，支持毛玻璃 / 柔和渐变 / 自定义壁纸图片、自定义提示语与副标题、跳过（`Esc`）与延后休息，支持「预览休息画面」。
- **健康统计与 CSV 导出**：记录今日用机时长、休息时长、休息完成率、峰值疲劳、24 小时分布、近 7/30 天趋势与每次休息明细，支持导出 UTF-8 CSV。
- **零依赖内置同步服务**：基于 `Network.framework` 的 HTTP/1.1 + WebSocket (RFC 6455) + Bonjour (`_eyebreak._tcp`) 服务，内置配对口令保护。

### iPhone 端（免签 PWA + Bark 推送）
- **扫码即用，永不过期**：在 Mac 端打开「手机同步与推送」页面，用 iPhone 相机扫码打开 → Safari 分享 → **「添加到主屏幕」**，即可获得全屏 App 体验。
- **毫秒级实时双向同步**：状态环、倒计时、疲劳进度、统计图表与 Mac 实时同步；可在手机端远程「立即休息 / 跳过 / 延后 / 暂停 / 重置」及修改规则。
- **Bark 锁屏强提醒**：在 App Store 免费下载开源应用 **Bark**，填入 Device Key 后，休息开始/结束时即使手机锁屏或不在同一 Wi-Fi 下也能秒收提醒。

## 构建与运行

```bash
chmod +x scripts/build_app.sh
./scripts/build_app.sh
open dist/EyeBreak.app
```

> 打包后的 `.app` 位于 `dist/EyeBreak.app`，构建脚本会自动使用钥匙串里的 `Apple Development` 证书签名（若无则回退 ad-hoc 签名）。首次启动时，macOS 会提示允许「本地网络」权限，请点击**允许**以便与 iPhone 同步。

## 数据存储位置

- 设置：`~/Library/Application Support/EyeBreak/settings.json`
- 统计记录：`~/Library/Application Support/EyeBreak/stats.json`
- 自定义壁纸：`~/Library/Application Support/EyeBreak/Wallpapers/`

## 开源协议

基于 [MIT License](LICENSE) 开源。
