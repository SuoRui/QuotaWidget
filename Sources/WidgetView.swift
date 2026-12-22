import SwiftUI
import AppKit

// MARK: - Native Frosted Glass Background

struct VisualEffectBlur: NSViewRepresentable {
    var material: NSVisualEffectView.Material = .hudWindow
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = .active
    }
}

// MARK: - Provider Color Themes (Matches WidgetKit Extension)

private struct FloatingProviderTheme {
    let title: String
    let brand: ModelBrand
    let outerStart: Color   // 5h ring
    let outerEnd: Color
    let innerStart: Color   // 1w ring
    let innerEnd: Color
    let lightOuterText: Color
    let lightInnerText: Color

    func outerLabelColor(for scheme: ColorScheme) -> Color {
        scheme == .dark ? outerStart : lightOuterText
    }

    func innerLabelColor(for scheme: ColorScheme) -> Color {
        scheme == .dark ? innerStart : lightInnerText
    }

    static let antigravityGemini = FloatingProviderTheme(
        title: "Gemini",
        brand: .gemini,
        outerStart: Color(red: 0.20, green: 0.76, blue: 1.00),
        outerEnd: Color(red: 0.22, green: 0.48, blue: 0.98),
        innerStart: Color(red: 0.52, green: 0.44, blue: 0.98),
        innerEnd: Color(red: 0.40, green: 0.30, blue: 0.92),
        lightOuterText: Color(red: 0.02, green: 0.50, blue: 0.86),
        lightInnerText: Color(red: 0.34, green: 0.24, blue: 0.84)
    )

    static let antigravityClaude = FloatingProviderTheme(
        title: "Claude",
        brand: .claude,
        outerStart: Color(red: 0.99, green: 0.72, blue: 0.18),
        outerEnd: Color(red: 0.96, green: 0.52, blue: 0.12),
        innerStart: Color(red: 0.98, green: 0.44, blue: 0.32),
        innerEnd: Color(red: 0.90, green: 0.30, blue: 0.26),
        lightOuterText: Color(red: 0.80, green: 0.46, blue: 0.02),
        lightInnerText: Color(red: 0.82, green: 0.26, blue: 0.18)
    )

    static let codex = FloatingProviderTheme(
        title: "Codex",
        brand: .codex,
        outerStart: Color(red: 0.18, green: 0.86, blue: 0.52),
        outerEnd: Color(red: 0.10, green: 0.72, blue: 0.46),
        innerStart: Color(red: 0.14, green: 0.78, blue: 0.72),
        innerEnd: Color(red: 0.06, green: 0.62, blue: 0.68),
        lightOuterText: Color(red: 0.04, green: 0.58, blue: 0.36),
        lightInnerText: Color(red: 0.04, green: 0.52, blue: 0.56)
    )

    static let ark = FloatingProviderTheme(
        title: "Ark",
        brand: .ark,
        outerStart: Color(red: 0.98, green: 0.38, blue: 0.62),
        outerEnd: Color(red: 0.88, green: 0.24, blue: 0.56),
        innerStart: Color(red: 0.82, green: 0.40, blue: 0.96),
        innerEnd: Color(red: 0.64, green: 0.28, blue: 0.90),
        lightOuterText: Color(red: 0.80, green: 0.14, blue: 0.42),
        lightInnerText: Color(red: 0.54, green: 0.18, blue: 0.78)
    )
}

private struct FloatingRingItem: Identifiable {
    let id: String
    let theme: FloatingProviderTheme
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let badgeText: String?
    let tooltip: String
}

// MARK: - Main Floating Desktop Widget View (Batteries Translucent Dual-Ring Style)

struct QuotaWidgetView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var viewModel: QuotaViewModel
    var onOpenDashboard: () -> Void
    var onResetPosition: () -> Void
    var onHideWidget: () -> Void
    var onQuit: () -> Void

    private var ringItems: [FloatingRingItem] {
        var items: [FloatingRingItem] = []
        if let groups = viewModel.antigravity?.groups {
            let agPlan = viewModel.antigravity?.formattedPlan ?? "PRO"
            for (idx, group) in groups.prefix(2).enumerated() {
                let lower = group.name.lowercased()
                let isClaude = lower.contains("claude") || lower.contains("gpt") || idx == 1
                let theme: FloatingProviderTheme = isClaude ? .antigravityClaude : .antigravityGemini
                let planLabel = isClaude ? "" : " (\(agPlan))"
                let tip = "Antigravity · \(theme.title)\(planLabel)\n5h: \(group.fiveHour.formattedPercent) (\(group.fiveHour.formattedResetCountdown(now: viewModel.nowTick)))\n1w: \(group.weekly.formattedPercent) (\(group.weekly.formattedResetCountdown(now: viewModel.nowTick)))"
                items.append(FloatingRingItem(
                    id: "ag-\(group.name)",
                    theme: theme,
                    fiveHour: group.fiveHour,
                    weekly: group.weekly,
                    badgeText: isClaude ? nil : agPlan,
                    tooltip: tip
                ))
            }
        }
        if let cx = viewModel.codex {
            let planStr = cx.formattedPlan.map { " (\($0))" } ?? ""
            let crStr = cx.formattedCredits.map { "\n余额: \($0)" } ?? ""
            let tip = "Codex\(planStr)\n5h: \(cx.fiveHour.formattedPercent) (\(cx.fiveHour.formattedResetCountdown(now: viewModel.nowTick)))\n1w: \(cx.weekly.formattedPercent) (\(cx.weekly.formattedResetCountdown(now: viewModel.nowTick)))\(crStr)"
            items.append(FloatingRingItem(
                id: "codex",
                theme: .codex,
                fiveHour: cx.fiveHour,
                weekly: cx.weekly,
                badgeText: cx.formattedPlan,
                tooltip: tip
            ))
        }
        if viewModel.showArkQuota, let ak = viewModel.ark,
           ak.mainWindow.remainingPercent != nil || ak.shortWindow.remainingPercent != nil {
            let balStr = ak.formattedBalanceSummary.map { "\n余额: \($0)" } ?? ""
            let tip = "Ark Agent Plan (\(ak.formattedBadge ?? "PLAN"))\n\(ak.shortWindow.label): \(ak.shortWindow.formattedPercent) (\(ak.shortWindow.formattedResetCountdown(now: viewModel.nowTick)))\n\(ak.mainWindow.label): \(ak.mainWindow.formattedPercent) (\(ak.mainWindow.formattedResetCountdown(now: viewModel.nowTick)))\(balStr)"
            items.append(FloatingRingItem(
                id: "ark",
                theme: .ark,
                fiveHour: ak.shortWindow,
                weekly: ak.mainWindow,
                badgeText: ak.formattedBadge,
                tooltip: tip
            ))
        }
        return items
    }

    var body: some View {
        VStack(spacing: 8) {
            headerBar

            if ringItems.isEmpty {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在同步 Antigravity 与 Codex 额度...")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 112)
            } else {
                HStack(spacing: ringItems.count >= 4 ? 5 : 8) {
                    ForEach(ringItems) { item in
                        let outerTint = item.theme.outerLabelColor(for: colorScheme)
                        let innerTint = item.theme.innerLabelColor(for: colorScheme)
                        let compact = ringItems.count >= 4

                        VStack(spacing: 3.5) {
                            FloatingDualRingGauge(
                                theme: item.theme,
                                fiveHour: item.fiveHour,
                                weekly: item.weekly,
                                now: viewModel.nowTick,
                                compact: compact
                            )

                            HStack(spacing: 3) {
                                Text(item.theme.title)
                                    .font(.system(size: compact ? 10 : 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if let badge = item.badgeText {
                                    Text(badge)
                                        .font(.system(size: compact ? 7 : 7.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(outerTint)
                                        .padding(.horizontal, compact ? 3 : 4)
                                        .padding(.vertical, 0.8)
                                        .background(Capsule().fill(outerTint.opacity(colorScheme == .dark ? 0.20 : 0.14)))
                                }
                            }

                            HStack(spacing: 2.5) {
                                Text(item.fiveHour.formattedPercent)
                                    .foregroundStyle(item.fiveHour.remainingPercent == nil ? Color.secondary.opacity(0.65) : outerTint)
                                Text("/")
                                    .foregroundStyle(Color.secondary.opacity(0.45))
                                Text(item.weekly.formattedPercent)
                                    .foregroundStyle(item.weekly.remainingPercent == nil ? Color.secondary.opacity(0.65) : innerTint)
                            }
                            .font(.system(size: compact ? 11 : 12, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .lineLimit(1)

                            Text("\(item.fiveHour.formattedResetCountdown(now: viewModel.nowTick, compact: true)) · \(item.weekly.formattedResetCountdown(now: viewModel.nowTick, compact: true))")
                                .font(.system(size: compact ? 8 : 8.5, weight: .medium, design: .rounded))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .help(item.tooltip)
                    }
                }
                .padding(.bottom, 2)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(width: ringItems.count >= 4 ? 388 : 348, height: 168)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.30), Color.white.opacity(0.08), Color.white.opacity(0.16)]
                            : [Color.black.opacity(0.14), Color.black.opacity(0.06), Color.black.opacity(0.10)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        )
        .onHover { hovering in
            withAnimation(.easeInOut(duration: 0.18)) {
                viewModel.isHoveringCard = hovering
            }
        }
    }

    private var cardBackground: some View {
        ZStack {
            VisualEffectBlur(material: .hudWindow, blendingMode: .behindWindow)
            colorScheme == .dark ? Color.black.opacity(0.22) : Color.white.opacity(0.18)
        }
    }

    // MARK: - Compact Translucent Header

    private var headerBar: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 6, height: 6)
                .shadow(color: statusDotColor.opacity(0.5), radius: 2.5)

            Text("外环 5h · 内环 1w · 圆点=剩余时间")
                .font(.system(size: 9.5, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Text("· \(viewModel.relativeUpdatedText)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.tertiary)
                .monospacedDigit()

            Spacer()

            HStack(spacing: 4) {
                headerIconButton(
                    systemName: "arrow.clockwise",
                    helpText: "立即刷新额度",
                    isSpinning: viewModel.isRefreshing
                ) {
                    viewModel.refreshNow()
                }

                headerIconButton(
                    systemName: viewModel.pinMode.symbolName,
                    helpText: "当前：\(viewModel.pinMode.title)（点击切换贴桌面/置顶）",
                    isActive: viewModel.pinMode == .floating
                ) {
                    viewModel.cyclePinMode()
                }

                settingsMenu
            }
            .opacity(viewModel.isHoveringCard || viewModel.isRefreshing ? 1.0 : 0.25)
        }
    }

    private var statusDotColor: Color {
        if viewModel.isRefreshing {
            return Color(red: 0.98, green: 0.72, blue: 0.22)
        }
        let agErr = viewModel.antigravity?.errorMessage != nil
        let cxErr = viewModel.codex?.errorMessage != nil
        if agErr && cxErr { return Color(red: 0.98, green: 0.36, blue: 0.36) }
        if agErr || cxErr { return Color(red: 0.98, green: 0.72, blue: 0.22) }
        return Color(red: 0.22, green: 0.92, blue: 0.56)
    }

    private func headerIconButton(
        systemName: String,
        helpText: String,
        isActive: Bool = false,
        isSpinning: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isActive ? Color.accentColor : Color.secondary)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(
                    isSpinning ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                    value: isSpinning
                )
                .frame(width: 20, height: 20)
                .background(
                    Circle().fill(isActive ? Color.accentColor.opacity(0.18) : Color.primary.opacity(0.08))
                )
        }
        .buttonStyle(.plain)
        .help(helpText)
    }

    private var settingsMenu: some View {
        Menu {
            Button("打开管理界面...") { onOpenDashboard() }
            Button("立即刷新") { viewModel.refreshNow() }
            Divider()
            Menu("窗口层级") {
                ForEach(WidgetPinMode.allCases) { mode in
                    Button {
                        viewModel.pinMode = mode
                    } label: {
                        HStack {
                            Text(mode.title)
                            if viewModel.pinMode == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            Menu("自动刷新间隔") {
                ForEach([60, 180, 300, 600], id: \.self) { sec in
                    Button {
                        viewModel.refreshIntervalSeconds = sec
                    } label: {
                        HStack {
                            Text("\(sec / 60) 分钟")
                            if viewModel.refreshIntervalSeconds == sec {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
            Toggle("位置锁定", isOn: $viewModel.isPositionLocked)
            Toggle("显示顶部状态栏图标", isOn: $viewModel.showMenuBarIcon)
            Toggle("菜单栏显示百分比", isOn: $viewModel.showMenuBarText)
                .disabled(!viewModel.showMenuBarIcon)
            Toggle("开机自动后台同步", isOn: $viewModel.launchAtLogin)
            Divider()
            Button("重置到屏幕右上角") { onResetPosition() }
            Button("隐藏独立桌面卡片") { onHideWidget() }
            Divider()
            Button("退出 AI Quotas") { onQuit() }
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.primary.opacity(0.08)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 20, height: 20)
        .help("更多设置")
    }
}

// MARK: - Dual Concentric Ring Gauge (Floating Card)

private struct FloatingDualRingGauge: View {
    @Environment(\.colorScheme) private var colorScheme
    let theme: FloatingProviderTheme
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let now: Date
    var compact: Bool = false

    private var outerDiameter: CGFloat { compact ? 56 : 64 }
    private var outerStroke: CGFloat { compact ? 5.2 : 5.8 }
    private var innerStroke: CGFloat { compact ? 4.5 : 5.0 }

    private var innerDiameter: CGFloat {
        outerDiameter - outerStroke * 2 - (compact ? 5.5 : 6.0)
    }

    var body: some View {
        let unifiedDotSize = max(4.0, innerStroke * 0.80)

        return ZStack {
            ringLayer(
                window: fiveHour,
                diameter: outerDiameter,
                stroke: outerStroke,
                dotSize: unifiedDotSize,
                track: Color.primary.opacity(colorScheme == .dark ? 0.13 : 0.08),
                startColor: theme.outerStart,
                endColor: theme.outerEnd,
                accentLabel: theme.outerLabelColor(for: colorScheme),
                dash: [4, 5],
                shadowRadius: 3
            )

            ringLayer(
                window: weekly,
                diameter: innerDiameter,
                stroke: innerStroke,
                dotSize: unifiedDotSize,
                track: Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.075),
                startColor: theme.innerStart,
                endColor: theme.innerEnd,
                accentLabel: theme.innerLabelColor(for: colorScheme),
                dash: [3, 4],
                shadowRadius: 2.5
            )

            // Center brand mark
            BrandMarkView(brand: theme.brand, size: compact ? 15.5 : 18)
        }
        .frame(width: outerDiameter + outerStroke, height: outerDiameter + outerStroke)
    }

    @ViewBuilder
    private func ringLayer(
        window: QuotaWindow,
        diameter: CGFloat,
        stroke: CGFloat,
        dotSize: CGFloat,
        track: Color,
        startColor: Color,
        endColor: Color,
        accentLabel: Color,
        dash: [CGFloat],
        shadowRadius: CGFloat
    ) -> some View {
        let timeRemaining = window.timeRemainingFraction(now: now)

        if window.remainingPercent != nil {
            Circle()
                .stroke(track, lineWidth: stroke)
                .frame(width: diameter, height: diameter)

            Circle()
                .trim(from: 0, to: max(window.clampedFraction, window.clampedFraction > 0 ? 0.02 : 0))
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [startColor, endColor, startColor]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: stroke, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .frame(width: diameter, height: diameter)
                .shadow(color: colorScheme == .dark ? startColor.opacity(0.32) : .clear, radius: shadowRadius)
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: window.clampedFraction)

            if let timeFrac = timeRemaining {
                paceTickMarker(
                    fraction: timeFrac,
                    radius: diameter / 2.0,
                    dotSize: dotSize
                )
            }
        } else {
            Circle()
                .stroke(
                    accentLabel.opacity(colorScheme == .dark ? 0.30 : 0.36),
                    style: StrokeStyle(lineWidth: stroke * 0.72, lineCap: .round, dash: dash)
                )
                .frame(width: diameter, height: diameter)
        }
    }

    private func paceTickMarker(
        fraction: Double,
        radius: CGFloat,
        dotSize: CGFloat
    ) -> some View {
        let clamped = min(max(fraction, 0.0), 1.0)
        let angle = -Double.pi / 2.0 + 2.0 * Double.pi * clamped
        let x = CGFloat(cos(angle)) * radius
        let y = CGFloat(sin(angle)) * radius

        let dotFill: Color = colorScheme == .dark
            ? Color.white.opacity(0.88)
            : Color(white: 0.24).opacity(0.85)

        return Circle()
            .fill(dotFill)
            .frame(width: dotSize, height: dotSize)
            .offset(x: x, y: y)
    }
}
