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

    static let antigravityGemini = FloatingProviderTheme(
        title: "Gemini",
        brand: .gemini,
        outerStart: Color(red: 0.24, green: 0.80, blue: 1.00),
        outerEnd: Color(red: 0.26, green: 0.52, blue: 1.00),
        innerStart: Color(red: 0.54, green: 0.46, blue: 1.00),
        innerEnd: Color(red: 0.42, green: 0.34, blue: 0.96)
    )

    static let antigravityClaude = FloatingProviderTheme(
        title: "Claude",
        brand: .claude,
        outerStart: Color(red: 1.00, green: 0.76, blue: 0.24),
        outerEnd: Color(red: 0.98, green: 0.56, blue: 0.16),
        innerStart: Color(red: 1.00, green: 0.48, blue: 0.36),
        innerEnd: Color(red: 0.94, green: 0.34, blue: 0.32)
    )

    static let codex = FloatingProviderTheme(
        title: "Codex",
        brand: .codex,
        outerStart: Color(red: 0.22, green: 0.92, blue: 0.56),
        outerEnd: Color(red: 0.12, green: 0.78, blue: 0.50),
        innerStart: Color(red: 0.18, green: 0.84, blue: 0.78),
        innerEnd: Color(red: 0.08, green: 0.66, blue: 0.72)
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
                        .foregroundStyle(Color.white.opacity(0.75))
                }
                .frame(maxWidth: .infinity, minHeight: 112)
            } else {
                HStack(spacing: 8) {
                    ForEach(ringItems) { item in
                        VStack(spacing: 6) {
                            FloatingDualRingGauge(
                                theme: item.theme,
                                fiveHour: item.fiveHour,
                                weekly: item.weekly
                            )

                            HStack(spacing: 4) {
                                Text(item.theme.title)
                                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.90))
                                    .lineLimit(1)
                                if let badge = item.badgeText {
                                    Text(badge)
                                        .font(.system(size: 8, weight: .bold, design: .rounded))
                                        .foregroundStyle(item.theme.outerStart)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(item.theme.outerStart.opacity(0.20)))
                                }
                            }

                            HStack(spacing: 3) {
                                Text(item.fiveHour.formattedPercent)
                                    .foregroundStyle(item.fiveHour.remainingPercent == nil ? Color.white.opacity(0.42) : item.theme.outerStart)
                                Text("/")
                                    .foregroundStyle(Color.white.opacity(0.32))
                                Text(item.weekly.formattedPercent)
                                    .foregroundStyle(item.weekly.remainingPercent == nil ? Color.white.opacity(0.42) : item.theme.innerStart)
                            }
                            .font(.system(size: 12.5, weight: .bold, design: .rounded))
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
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .frame(width: 348, height: 168)
        .background(cardBackground)
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(0.32),
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.18)
                        ],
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
            Color.black.opacity(0.24)
        }
    }

    // MARK: - Compact Translucent Header

    private var headerBar: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(statusDotColor)
                .frame(width: 6, height: 6)
                .shadow(color: statusDotColor.opacity(0.6), radius: 2.5)

            Text("外环 5h · 内环 1w")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.62))

            Text("· \(viewModel.relativeUpdatedText)")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.46))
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
                .foregroundStyle(isActive ? Color(red: 0.24, green: 0.80, blue: 1.0) : Color.white.opacity(0.78))
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(
                    isSpinning ? .linear(duration: 0.9).repeatForever(autoreverses: false) : .default,
                    value: isSpinning
                )
                .frame(width: 20, height: 20)
                .background(
                    Circle().fill(Color.white.opacity(isActive ? 0.18 : 0.10))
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
                .foregroundStyle(Color.white.opacity(0.78))
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.white.opacity(0.10)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: 20, height: 20)
        .help("更多设置")
    }
}

// MARK: - Dual Concentric Ring Gauge (Floating Card)

private struct FloatingDualRingGauge: View {
    let theme: FloatingProviderTheme
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow

    private let outerDiameter: CGFloat = 70
    private let outerStroke: CGFloat = 6.2
    private let innerStroke: CGFloat = 5.4

    private var innerDiameter: CGFloat {
        outerDiameter - outerStroke * 2 - 6.5
    }

    var body: some View {
        ZStack {
            // Outer ring: 5h
            if fiveHour.remainingPercent != nil {
                Circle()
                    .stroke(Color.white.opacity(0.15), lineWidth: outerStroke)
                    .frame(width: outerDiameter, height: outerDiameter)

                Circle()
                    .trim(from: 0, to: max(fiveHour.clampedFraction, fiveHour.clampedFraction > 0 ? 0.02 : 0))
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [theme.outerStart, theme.outerEnd, theme.outerStart]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: outerStroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: outerDiameter, height: outerDiameter)
                    .shadow(color: theme.outerStart.opacity(0.35), radius: 3)
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: fiveHour.clampedFraction)
            } else {
                Circle()
                    .stroke(
                        theme.outerStart.opacity(0.28),
                        style: StrokeStyle(lineWidth: outerStroke * 0.72, lineCap: .round, dash: [4, 5])
                    )
                    .frame(width: outerDiameter, height: outerDiameter)
            }

            // Inner ring: 1w
            if weekly.remainingPercent != nil {
                Circle()
                    .stroke(Color.white.opacity(0.13), lineWidth: innerStroke)
                    .frame(width: innerDiameter, height: innerDiameter)

                Circle()
                    .trim(from: 0, to: max(weekly.clampedFraction, weekly.clampedFraction > 0 ? 0.02 : 0))
                    .stroke(
                        AngularGradient(
                            gradient: Gradient(colors: [theme.innerStart, theme.innerEnd, theme.innerStart]),
                            center: .center
                        ),
                        style: StrokeStyle(lineWidth: innerStroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: innerDiameter, height: innerDiameter)
                    .shadow(color: theme.innerStart.opacity(0.30), radius: 2.5)
                    .animation(.spring(response: 0.45, dampingFraction: 0.85), value: weekly.clampedFraction)
            } else {
                Circle()
                    .stroke(
                        theme.innerStart.opacity(0.25),
                        style: StrokeStyle(lineWidth: innerStroke * 0.72, lineCap: .round, dash: [3, 4])
                    )
                    .frame(width: innerDiameter, height: innerDiameter)
            }

            // Center brand mark
            BrandMarkView(brand: theme.brand, size: 20)
        }
        .frame(width: outerDiameter + outerStroke, height: outerDiameter + outerStroke)
    }
}
