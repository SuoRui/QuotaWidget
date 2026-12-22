import SwiftUI
import AppKit

struct DashboardWindowView: View {
    @ObservedObject var viewModel: QuotaViewModel
    var onResetWidgetPosition: () -> Void
    var onQuit: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            contentArea
        }
        .frame(minWidth: 680, idealWidth: 720, minHeight: 500, idealHeight: 540)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Native Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // App Identity Header (below traffic lights)
            HStack(spacing: 10) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 34, height: 34)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .shadow(color: .black.opacity(0.22), radius: 3, y: 1)

                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Quotas")
                        .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    HStack(spacing: 4) {
                        Circle()
                            .fill(sidebarStatusColor)
                            .frame(width: 6, height: 6)
                        Text(viewModel.isRefreshing ? "同步中..." : viewModel.relativeUpdatedText)
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 38)
            .padding(.bottom, 18)

            // Navigation List
            VStack(spacing: 4) {
                ForEach(DashboardTab.allCases) { tab in
                    sidebarItem(tab)
                }
            }
            .padding(.horizontal, 10)

            Spacer()

            // Quick Sync Action in Sidebar Footer
            VStack(spacing: 10) {
                Button {
                    viewModel.refreshNow()
                } label: {
                    HStack(spacing: 6) {
                        if viewModel.isRefreshing {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.75)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        Text(viewModel.isRefreshing ? "正在同步..." : "立即同步额度")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color.accentColor.opacity(0.16))
                    )
                    .foregroundStyle(Color.accentColor)
                }
                .buttonStyle(.plain)
                .disabled(viewModel.isRefreshing)

                HStack {
                    Text("每 \(max(1, viewModel.refreshIntervalSeconds / 60)) 分钟自动同步")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.tertiary)
                    Spacer()
                    Text("v1.2")
                        .font(.system(size: 10, weight: .medium, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 4)
            }
            .padding(12)
        }
        .frame(width: 186)
        .background(VisualEffectBlur(material: .sidebar, blendingMode: .behindWindow))
    }

    private func sidebarItem(_ tab: DashboardTab) -> some View {
        let isSelected = viewModel.selectedTab == tab
        return Button {
            viewModel.selectedTab = tab
        } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.symbolName)
                    .font(.system(size: 13, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    .frame(width: 18)

                Text(tab.title)
                    .font(.system(size: 12.5, weight: isSelected ? .semibold : .regular, design: .rounded))
                    .foregroundStyle(isSelected ? .primary : .secondary)

                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isSelected ? Color.primary.opacity(0.09) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var sidebarStatusColor: Color {
        if viewModel.isRefreshing {
            return Color(red: 0.98, green: 0.72, blue: 0.22)
        }
        let agErr = viewModel.antigravity?.errorMessage != nil
        let cxErr = viewModel.codex?.errorMessage != nil
        if agErr && cxErr { return Color(red: 0.98, green: 0.36, blue: 0.36) }
        if agErr || cxErr { return Color(red: 0.98, green: 0.72, blue: 0.22) }
        return Color(red: 0.20, green: 0.82, blue: 0.56)
    }

    // MARK: - Main Content Area

    @ViewBuilder
    private var contentArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                switch viewModel.selectedTab {
                case .overview:
                    overviewPage
                case .widget:
                    widgetPage
                case .settings:
                    settingsPage
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 26)
            .padding(.bottom, 24)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Tab 1: Overview

    private var overviewPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("订阅额度总览")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                    Text(lastSyncExactString)
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                HStack(spacing: 6) {
                    SourceStatusChip(name: "agy", isOK: viewModel.antigravity?.errorMessage == nil && viewModel.antigravity != nil)
                    SourceStatusChip(name: "codex", isOK: viewModel.codex?.errorMessage == nil && viewModel.codex != nil)
                    if viewModel.showArkQuota && (viewModel.ark != nil || ArkFetcher.isInstalled()) {
                        SourceStatusChip(name: "ark", isOK: viewModel.ark?.errorMessage == nil && viewModel.ark != nil)
                    }
                }
            }

            // Antigravity Card
            DashboardSectionCard(
                title: "Antigravity",
                brand: .gemini,
                gradient: [Color(red: 0.24, green: 0.62, blue: 1.0), Color(red: 0.54, green: 0.38, blue: 0.98)],
                badges: antigravityBadges,
                errorMessage: viewModel.antigravity?.errorMessage
            ) {
                if let ag = viewModel.antigravity, !ag.groups.isEmpty {
                    VStack(spacing: 14) {
                        ForEach(Array(ag.groups.enumerated()), id: \.element.id) { idx, group in
                            if idx > 0 {
                                Divider().opacity(0.4)
                            }
                            let isClaude = group.name.lowercased().contains("claude") || group.name.lowercased().contains("gpt") || idx == 1
                            let groupTitle = isClaude ? "Claude" : "Gemini"
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    BrandMarkView(brand: isClaude ? .claude : .gemini, size: 15)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(groupTitle)
                                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                                        if let sub = group.subtitle {
                                            Text(sub)
                                                .font(.system(size: 10.5, design: .rounded))
                                                .foregroundStyle(.secondary)
                                                .lineLimit(1)
                                        }
                                    }
                                }

                                HStack(spacing: 12) {
                                    DashboardQuotaRingCard(
                                        title: "5 小时窗口",
                                        window: group.fiveHour,
                                        now: viewModel.nowTick
                                    )
                                    DashboardQuotaRingCard(
                                        title: "每周窗口 (1w)",
                                        window: group.weekly,
                                        now: viewModel.nowTick
                                    )
                                }
                            }
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(viewModel.antigravity?.errorMessage ?? "正在获取 Antigravity 额度...")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
            }

            // Codex Card
            DashboardSectionCard(
                title: "Codex",
                brand: .codex,
                gradient: [Color(red: 0.14, green: 0.78, blue: 0.60), Color(red: 0.12, green: 0.60, blue: 0.78)],
                badges: codexBadges,
                errorMessage: viewModel.codex?.errorMessage
            ) {
                if let cx = viewModel.codex {
                    HStack(spacing: 12) {
                        DashboardQuotaRingCard(
                            title: "5 小时窗口",
                            window: cx.fiveHour,
                            now: viewModel.nowTick
                        )
                        DashboardQuotaRingCard(
                            title: "每周窗口 (1w)",
                            window: cx.weekly,
                            now: viewModel.nowTick
                        )
                    }
                } else {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在获取 Codex 额度...")
                            .font(.system(size: 12, design: .rounded))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
            }

            // Ark Agent Plan Card (auto-shown when byted-arkcli is installed & enabled)
            if viewModel.showArkQuota && (viewModel.ark != nil || ArkFetcher.isInstalled()) {
                DashboardSectionCard(
                    title: "Ark Agent Plan",
                    brand: .ark,
                    gradient: [Color(red: 0.96, green: 0.34, blue: 0.60), Color(red: 0.70, green: 0.30, blue: 0.92)],
                    badges: arkBadges,
                    errorMessage: viewModel.ark?.errorMessage
                ) {
                    if let ak = viewModel.ark {
                        HStack(spacing: 12) {
                            DashboardQuotaRingCard(
                                title: "短期窗口 (\(ak.shortWindow.label))",
                                window: ak.shortWindow,
                                now: viewModel.nowTick
                            )
                            DashboardQuotaRingCard(
                                title: ak.mainWindow.label == "1m" ? "月度窗口 (1m)" : "主窗口 (\(ak.mainWindow.label))",
                                window: ak.mainWindow,
                                now: viewModel.nowTick
                            )
                        }
                    } else {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("正在获取 Ark Agent Plan 额度...")
                                .font(.system(size: 12, design: .rounded))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
        }
    }

    private var antigravityBadges: [(String, Color)] {
        let plan = viewModel.antigravity?.formattedPlan ?? viewModel.antigravityPlanTier.uppercased()
        guard !plan.isEmpty else { return [] }
        return [(plan, Color(red: 0.24, green: 0.74, blue: 1.0))]
    }

    private var codexBadges: [(String, Color)] {
        var result: [(String, Color)] = []
        if let plan = viewModel.codex?.formattedPlan {
            result.append((plan, Color(red: 0.16, green: 0.76, blue: 0.58)))
        }
        if let cr = viewModel.codex?.formattedCredits {
            result.append((cr, .secondary))
        }
        return result
    }

    private var arkBadges: [(String, Color)] {
        var result: [(String, Color)] = []
        if let badge = viewModel.ark?.formattedBadge {
            result.append((badge, Color(red: 0.94, green: 0.34, blue: 0.60)))
        }
        if let bal = viewModel.ark?.formattedBalanceSummary {
            result.append((bal, .secondary))
        }
        if let boost = viewModel.ark?.formattedBooster {
            result.append(("加量包 \(boost)", Color(red: 0.74, green: 0.36, blue: 0.94)))
        }
        return result
    }

    private var lastSyncExactString: String {
        guard let last = viewModel.lastUpdated else {
            return "尚未同步，点击左侧按钮立即拉取"
        }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return "上次同步：\(df.string(from: last))"
    }

    // MARK: - Tab 2: Widgets & Appearance

    private var widgetPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("桌面小组件与外观")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("同时支持 macOS 原生 WidgetKit 桌面小组件与独立悬浮卡片")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            // Native macOS WidgetKit section
            SettingsGroupBox(title: "macOS 系统原生小组件（WidgetKit）") {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("已注册中号（Medium）与大号（Large）小组件", systemImage: "checkmark.seal.fill")
                            .font(.system(size: 12.5, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 0.20, green: 0.82, blue: 0.56))
                        Spacer()
                    }
                    Text("在桌面空白处右键 → 「编辑小组件」 → 搜索 AI Quotas 即可添加到桌面或通知中心。点击桌面小组件可随时触发立即同步。")
                        .font(.system(size: 11.5, design: .rounded))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    HStack(spacing: 10) {
                        Button("立即拉取并推送到系统小组件") {
                            viewModel.refreshNow()
                            viewModel.forceReloadSystemWidget()
                        }
                        .controlSize(.regular)
                    }
                }
            }

            // Standalone Floating Card section
            SettingsGroupBox(title: "独立桌面毛玻璃卡片") {
                VStack(spacing: 12) {
                    SettingsRow(
                        title: "显示独立桌面卡片",
                        subtitle: "如果已在桌面添加了系统原生小组件，可关闭此项避免重复显示"
                    ) {
                        Toggle("", isOn: $viewModel.showFloatingWidget)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "卡片窗口层级",
                        subtitle: "选择贴在桌面壁纸上方，或置顶悬浮在其他窗口之上"
                    ) {
                        Picker("", selection: $viewModel.pinMode) {
                            ForEach(WidgetPinMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 130)
                        .disabled(!viewModel.showFloatingWidget)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "锁定卡片位置",
                        subtitle: "防止日常操作桌面时误拖动卡片"
                    ) {
                        Toggle("", isOn: $viewModel.isPositionLocked)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .disabled(!viewModel.showFloatingWidget)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "重置卡片位置",
                        subtitle: "将独立卡片复位到主屏幕右上角"
                    ) {
                        Button("复位到右上角") {
                            viewModel.showFloatingWidget = true
                            onResetWidgetPosition()
                        }
                        .controlSize(.small)
                    }
                }
            }

            // Appearance
            SettingsGroupBox(title: "外观主题") {
                SettingsRow(
                    title: "应用与悬浮卡片配色",
                    subtitle: "系统原生 WidgetKit 小组件自动跟随 macOS 桌面风格"
                ) {
                    Picker("", selection: $viewModel.appearance) {
                        ForEach(WidgetAppearance.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 210)
                }
            }
        }
    }

    // MARK: - Tab 3: Sync & Preferences

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text("同步与偏好设置")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                Text("控制后台自动定时同步、状态栏显示与开机启动行为")
                    .font(.system(size: 11.5, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            SettingsGroupBox(title: "自动定时同步") {
                VStack(spacing: 12) {
                    SettingsRow(
                        title: "定时同步间隔",
                        subtitle: "后台定时拉取 agy 与 codex 额度，并自动推送更新到桌面小组件"
                    ) {
                        Picker("", selection: $viewModel.refreshIntervalSeconds) {
                            Text("每 1 分钟").tag(60)
                            Text("每 3 分钟").tag(180)
                            Text("每 5 分钟").tag(300)
                            Text("每 10 分钟").tag(600)
                        }
                        .labelsHidden()
                        .frame(width: 130)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "开机自动后台同步",
                        subtitle: "登录 macOS 后自动在后台静默启动同步服务，不弹出管理窗口"
                    ) {
                        Toggle("", isOn: $viewModel.launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "Gemini / Antigravity 订阅级别标识",
                        subtitle: "agy /usage 接口未直接返回套餐字段，可在此切换显示徽章"
                    ) {
                        Picker("", selection: $viewModel.antigravityPlanTier) {
                            Text("PRO").tag("pro")
                            Text("ULTRA").tag("ultra")
                            Text("FREE").tag("free")
                        }
                        .labelsHidden()
                        .frame(width: 110)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "显示 Ark Agent Plan 额度",
                        subtitle: "通过本机 byted-arkcli 读取字节云方舟员工 Agent Plan 套餐余额（未安装时自动隐藏）"
                    ) {
                        Toggle("", isOn: $viewModel.showArkQuota)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }
                }
            }

            SettingsGroupBox(title: "顶部状态栏（Menu Bar）") {
                VStack(spacing: 12) {
                    SettingsRow(
                        title: "显示状态栏图标",
                        subtitle: "可随时关闭，不占用顶部状态栏空间；关闭后可从「应用程序」或 Spotlight 打开本界面"
                    ) {
                        Toggle("", isOn: $viewModel.showMenuBarIcon)
                            .labelsHidden()
                            .toggleStyle(.switch)
                    }

                    Divider().opacity(0.4)

                    SettingsRow(
                        title: "状态栏显示实时百分比",
                        subtitle: "在状态栏图标旁紧凑显示 AG 与 CX 的剩余百分比"
                    ) {
                        Toggle("", isOn: $viewModel.showMenuBarText)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .disabled(!viewModel.showMenuBarIcon)
                    }
                }
            }

            SettingsGroupBox(title: "应用后台驻留") {
                SettingsRow(
                    title: "关闭本窗口时保持后台同步",
                    subtitle: "点左上角关闭按钮仅收起管理界面，后台会继续为桌面小组件自动刷新；如需彻底停止可点击右侧退出"
                ) {
                    Button("退出 AI Quotas") {
                        onQuit()
                    }
                    .foregroundStyle(Color(red: 0.95, green: 0.34, blue: 0.34))
                    .controlSize(.regular)
                }
            }
        }
    }
}

// MARK: - Dashboard Components

private struct SourceStatusChip: View {
    let name: String
    let isOK: Bool

    var body: some View {
        HStack(spacing: 4) {
            Circle()
                .fill(isOK ? Color(red: 0.20, green: 0.82, blue: 0.56) : Color(red: 0.98, green: 0.65, blue: 0.22))
                .frame(width: 6, height: 6)
            Text(name)
                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(Color.primary.opacity(0.06)))
    }
}

private struct DashboardSectionCard<Content: View>: View {
    let title: String
    let brand: ModelBrand
    let gradient: [Color]
    let badges: [(String, Color)]
    let errorMessage: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(LinearGradient(colors: gradient, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 24, height: 24)
                    BrandMarkView(brand: brand, size: 14, forceLightOnDark: true)
                }

                Text(title)
                    .font(.system(size: 15, weight: .bold, design: .rounded))

                ForEach(Array(badges.enumerated()), id: \.offset) { _, badge in
                    Text(badge.0)
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(badge.1)
                        .monospacedDigit()
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(badge.1.opacity(0.14)))
                }

                Spacer()

                if let err = errorMessage {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .foregroundStyle(Color(red: 0.98, green: 0.52, blue: 0.28))
                        .lineLimit(1)
                }
            }

            content()
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                )
        )
    }
}

private struct DashboardQuotaRingCard: View {
    @Environment(\.colorScheme) private var colorScheme
    let title: String
    let window: QuotaWindow
    let now: Date

    var body: some View {
        let timeRemaining = window.timeRemainingFraction(now: now)

        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .stroke(Color.primary.opacity(0.09), lineWidth: 5)

                if window.remainingPercent != nil {
                    Circle()
                        .trim(from: 0, to: window.clampedFraction)
                        .stroke(
                            window.healthColor,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                        .animation(.spring(response: 0.45, dampingFraction: 0.85), value: window.clampedFraction)
                }

                // Borderless pace micro-dot: soft white in Dark Mode, dark gray in Light Mode
                if let timeFrac = timeRemaining {
                    let clamped = min(max(timeFrac, 0.0), 1.0)
                    let angle = -Double.pi / 2.0 + 2.0 * Double.pi * clamped
                    let radius: CGFloat = 22.0
                    let dotFill: Color = colorScheme == .dark
                        ? Color.white.opacity(0.86)
                        : Color(white: 0.24).opacity(0.85)
                    Circle()
                        .fill(dotFill)
                        .frame(width: 3.4, height: 3.4)
                        .offset(x: CGFloat(cos(angle)) * radius, y: CGFloat(sin(angle)) * radius)
                }

                Text(window.formattedPercent)
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(window.remainingPercent == nil ? .secondary : .primary)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                Text(window.formattedResetCountdown(now: now))
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .monospacedDigit()

                if let wall = window.formattedResetWallClock(now: now) {
                    Text("重置：\(wall)")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                } else {
                    Text(window.remainingPercent == nil ? "当前套餐无此限制" : "尚未消耗此窗口")
                        .font(.system(size: 10, design: .rounded))
                        .foregroundStyle(.tertiary)
                }
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color.primary.opacity(0.035))
        )
    }
}

private struct SettingsGroupBox<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(.secondary)
                .padding(.leading, 4)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
                    )
            )
        }
    }
}

private struct SettingsRow<Control: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder let control: () -> Control

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                Text(subtitle)
                    .font(.system(size: 11, design: .rounded))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            control()
        }
    }
}
