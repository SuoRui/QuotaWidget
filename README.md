<p align="center">
  <img src="assets/app-icon.png" width="128" height="128" alt="AI Quotas Icon" />
</p>

<h1 align="center">QuotaWidget (AI Quotas)</h1>

<p align="center">
  轻量级原生 macOS 桌面小组件与订阅额度监控应用，实时追踪 <b>Antigravity (Gemini / Claude)</b>、<b>OpenAI Codex</b> 与 <b>Ark Agent Plan</b> 的滚动 / 周期剩余额度与重置进度。
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-000000?logo=apple" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Arch-Apple%20Silicon%20(arm64)-38BDF8" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20WidgetKit-F05138?logo=swift&logoColor=white" alt="SwiftUI + WidgetKit" />
  <img src="https://img.shields.io/badge/License-MIT-22C55E" alt="MIT License" />
</p>

---

## 核心特性

- **半透明双圆环桌面小组件（仿 macOS 原生电池小组件风格）**
  - 同时提供 **macOS 系统原生 WidgetKit 小组件**（中号 Medium / 大号 Large，右键桌面 →「编辑小组件」添加）与**独立桌面悬浮毛玻璃卡片**。
  - **外环 = `5h` 滚动窗口**、**内环 = `1w` / `1m` 周期窗口**（未限制窗口自动显示虚线环）；轨道内置无边框**重置进度小圆点**，直观对比剩余额度与剩余时间节奏（自动适配深色 / 浅色模式）。
  - 专属厂商配色与自定义矢量模型标记（支持 3 环 / 4 环自动布局）：
    - **Gemini (`PRO`)**：天青蓝 / 电光靛双环 + Gemini 四角星标
    - **Claude**：琥珀金 / 珊瑚橙双环 + Claude 日芒星标
    - **Codex (`PRO`)**：薄荷绿 / 青碧绿双环 + OpenAI 六瓣花环
    - **Ark (`TEAM` / Agent Plan)**：玫瑰红 / 品红双环 + 多面棱镜标（实时展示月度剩余余额与 `1m` 重置倒计时；未安装 `byted-arkcli` 时自动隐藏）
- **原生 macOS 管理界面**
  - 毛玻璃侧边栏 + 额度总览 / 桌面小组件 / 同步与偏好三大面板，完整展示各模型组 `5h` & `1w`/`1m` 剩余比例、倒计时、精确本地重置时间、Codex 积分余额与 Ark 月度余额。
  - 支持**关闭顶部状态栏图标**（不占菜单栏空间，随时可从「应用程序」或 Spotlight 重新打开管理界面）。
  - 关闭管理窗口后自动隐藏程序坞图标，静默驻留后台持续为系统小组件同步数据。
- **全自动同步机制**
  - 可配置每 **1 / 3 / 5 / 10 分钟** 自动后台刷新，并通过 `WidgetCenter` 即时推送到系统小组件。
  - 支持**点击桌面小组件立即刷新**、**Mac 休眠唤醒自动刷新**、**过期数据橙色提醒**、以及**开机静默后台自启**（LaunchAgent `--background`）。
- **零外部依赖、零 Xcode 即可编译**
  - 纯原生 SwiftUI + AppKit + WidgetKit，无需 Electron，内存极低；本机仅需 Xcode Command Line Tools 即可一键编译打包。

---

## 环境要求

- **机型与系统**：Apple Silicon Mac（M 系列芯片，`arm64`），macOS 14.0（Sonoma）及以上
- **本地 CLI（至少登录其中之一）**：
  - **Antigravity CLI (`agy`)**：通过官方 `agy -p "/usage" --output-format json` 读取本地登录态额度
  - **Codex CLI (`codex`)**：通过官方 `codex app-server` JSON-RPC `account/rateLimits/read` 读取实时限额与积分余额
  - **Ark Connector CLI (`byted-arkcli`，可选)**：通过官方 `byted-arkcli plans get-seat-info` 与 `byted-arkcli usage plan` 读取 Agent Plan 套餐与月度余额

> 应用完全在本地运行，不上传任何凭据或个人数据，也不会读取浏览器 Cookie。

---

## 安装方式

### 方式一：从 Releases 直接下载（推荐）

1. 前往 [Releases](https://github.com/SuoRui/QuotaWidget/releases) 页面下载最新的 `.dmg`（或 `.zip`）。
2. 将 **`QuotaWidget.app`** 拖入 `/Applications`（或 `~/Applications`）。
3. **解除未公证下载隔离标记**（由于本项目使用本地 Ad-hoc 签名、未购买 Apple Developer 付费公证证书，首次运行前需在终端执行一次）：
   ```bash
   xattr -dr com.apple.quarantine /Applications/QuotaWidget.app
   open /Applications/QuotaWidget.app
   ```
4. **添加 macOS 系统桌面小组件**：
   - 在桌面空白处右键 → **编辑小组件** → 搜索 **AI Quotas**，拖出中号或大号小组件即可。
   - 若「编辑小组件」列表未立即出现，可在终端执行一次扩展注册：
     ```bash
     pluginkit -a /Applications/QuotaWidget.app/Contents/PlugIns/QuotaWidgetExtension.appex
     pluginkit -e use -i com.local.quotawidget.extension
     ```
   - 添加完系统原生小组件后，如果不想重复显示，可在应用管理界面的 **「桌面小组件」** 中关闭「显示独立桌面卡片」。

### 方式二：从源码一键编译安装

仅需系统已安装 Command Line Tools（`xcode-select --install`），无需安装完整 Xcode：

```bash
git clone https://github.com/SuoRui/QuotaWidget.git
cd QuotaWidget
./build.sh
./install.sh
```

验证本机 CLI 拉取是否正常：

```bash
~/Applications/QuotaWidget.app/Contents/MacOS/QuotaWidget --test-fetch
```

打包分发安装包（生成 `.dmg`、`.zip` 与 `SHA256SUMS.txt`）：

```bash
./scripts/package_release.sh
```

---

## 项目结构

```text
QuotaWidget/
├── Sources/
│   ├── Models.swift                       # 额度数据模型、倒计时与重置时间格式化
│   ├── BrandMarks.swift                   # Gemini / Claude / OpenAI / Ark 原生矢量标记
│   ├── QuotaFetchers.swift                # agy / codex app-server / byted-arkcli 并发拉取与解析
│   ├── QuotaViewModel.swift               # 定时刷新调度、本地缓存、LaunchAgent 管理
│   ├── WidgetView.swift                   # 半透明双环独立桌面卡片
│   ├── DashboardWindowView.swift          # 原生 macOS 管理界面（总览/小组件/偏好）
│   ├── AppDelegate.swift                  # 窗口生命周期、状态栏开关、URL 刷新与唤醒同步
│   ├── main.swift                         # 单实例唤醒与 --test-fetch 调试入口
│   └── WidgetExtension/
│       ├── QuotaWidgetExtension.swift     # macOS 原生 WidgetKit 扩展（中号/大号双环）
│       └── Entitlements.plist             # 小组件沙盒与只读缓存共享权限
├── scripts/
│   ├── generate_icon.swift                # CoreGraphics 矢量生成多分辨率 AppIcon.icns
│   └── package_release.sh                 # 一键构建 DMG / ZIP 与 SHA256 校验文件
├── Resources/
│   └── AppIcon.icns                       # 自定义 macOS 应用图标
├── assets/
│   └── app-icon.png                       # README 展示图标
├── build.sh                               # 编译主程序与 WidgetKit .appex 并签名
├── install.sh                             # 安装到 ~/Applications 并注册 LaunchServices/PlugInKit
└── LICENSE                                # MIT License
```

---

## 常见问题

- **为什么原生桌面小组件需要保持主程序在后台运行？**
  macOS 原生 WidgetKit 扩展运行在严格沙盒中，无法直接拉起外部 CLI（`agy` / `codex` / `byted-arkcli`）。因此由轻量主程序在后台定时拉取额度、写入 `~/Library/Application Support/QuotaWidget/cache.json`，并通过 `WidgetCenter.shared.reloadAllTimelines()` 立即推送更新到桌面小组件。
- **关闭状态栏图标后，如何重新打开管理界面？**
  直接通过 **Spotlight**（`⌘ + Space`）搜索 **AI Quotas**，或在「应用程序」中双击 `QuotaWidget.app`，即可立即唤出管理界面。
- **Antigravity 的套餐徽章（PRO / ULTRA / FREE）怎么改？**
  由于 `agy -p "/usage"` 暂未直接下发套餐等级字段，默认按 5h 窗口显示 `PRO`，可在管理界面的 **「同步与偏好」** 中随时切换。

---

## License

[MIT License](LICENSE)
