import WidgetKit
import SwiftUI
import Darwin

// MARK: - Shared Cache Reader (Sandbox-safe real home resolution)

private struct SharedDiskCache: Codable {
    let antigravity: AntigravitySnapshot?
    let codex: CodexSnapshot?
    let lastUpdated: Date?
}

private enum SharedCacheReader {
    static func realHomeDirectory() -> String {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }

    static func load() -> SharedDiskCache? {
        let home = realHomeDirectory()
        let path = "\(home)/Library/Application Support/QuotaWidget/cache.json"
        let url = URL(fileURLWithPath: path)
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(SharedDiskCache.self, from: data) else {
            return nil
        }
        return decoded
    }
}

// MARK: - Provider Theme & Ring Model

private struct ProviderRingTheme {
    let title: String
    let brand: ModelBrand
    let outerStart: Color   // 5h ring
    let outerEnd: Color
    let innerStart: Color   // 1w ring
    let innerEnd: Color
    let labelTint: Color

    static let antigravityGemini = ProviderRingTheme(
        title: "Gemini",
        brand: .gemini,
        outerStart: Color(red: 0.24, green: 0.80, blue: 1.00),  // Sky Cyan (5h)
        outerEnd: Color(red: 0.26, green: 0.52, blue: 1.00),
        innerStart: Color(red: 0.54, green: 0.46, blue: 1.00),  // Electric Indigo (1w)
        innerEnd: Color(red: 0.42, green: 0.34, blue: 0.96),
        labelTint: Color(red: 0.45, green: 0.82, blue: 1.00)
    )

    static let antigravityClaude = ProviderRingTheme(
        title: "Claude",
        brand: .claude,
        outerStart: Color(red: 1.00, green: 0.76, blue: 0.24),  // Warm Amber (5h)
        outerEnd: Color(red: 0.98, green: 0.56, blue: 0.16),
        innerStart: Color(red: 1.00, green: 0.48, blue: 0.36),  // Coral Orange (1w)
        innerEnd: Color(red: 0.94, green: 0.34, blue: 0.32),
        labelTint: Color(red: 1.00, green: 0.74, blue: 0.36)
    )

    static let codex = ProviderRingTheme(
        title: "Codex",
        brand: .codex,
        outerStart: Color(red: 0.22, green: 0.92, blue: 0.56),  // Batteries Neon Mint (5h)
        outerEnd: Color(red: 0.12, green: 0.78, blue: 0.50),
        innerStart: Color(red: 0.18, green: 0.84, blue: 0.78),  // Bright Teal (1w)
        innerEnd: Color(red: 0.08, green: 0.66, blue: 0.72),
        labelTint: Color(red: 0.28, green: 0.92, blue: 0.62)
    )
}

private struct RingItem: Identifiable {
    let id: String
    let theme: ProviderRingTheme
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let badgeText: String?
}

// MARK: - Timeline Entry & Provider

struct QuotaTimelineEntry: TimelineEntry {
    let date: Date
    let antigravity: AntigravitySnapshot?
    let codex: CodexSnapshot?
    let lastUpdated: Date?
    let isPlaceholder: Bool

    fileprivate var ringItems: [RingItem] {
        var items: [RingItem] = []
        if let groups = antigravity?.groups {
            let agPlan = antigravity?.formattedPlan ?? "PRO"
            for (idx, group) in groups.prefix(2).enumerated() {
                let lower = group.name.lowercased()
                let isClaude = lower.contains("claude") || lower.contains("gpt") || idx == 1
                let theme: ProviderRingTheme = isClaude ? .antigravityClaude : .antigravityGemini
                items.append(RingItem(
                    id: "ag-\(group.name)",
                    theme: theme,
                    fiveHour: group.fiveHour,
                    weekly: group.weekly,
                    badgeText: isClaude ? nil : agPlan
                ))
            }
        }
        if let cx = codex {
            items.append(RingItem(
                id: "codex",
                theme: .codex,
                fiveHour: cx.fiveHour,
                weekly: cx.weekly,
                badgeText: cx.formattedPlan
            ))
        }
        return items
    }
}

struct QuotaTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> QuotaTimelineEntry {
        Self.sampleEntry(date: Date(), isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (QuotaTimelineEntry) -> Void) {
        if let cache = SharedCacheReader.load() {
            completion(QuotaTimelineEntry(
                date: Date(),
                antigravity: cache.antigravity,
                codex: cache.codex,
                lastUpdated: cache.lastUpdated,
                isPlaceholder: false
            ))
        } else {
            completion(Self.sampleEntry(date: Date(), isPlaceholder: context.isPreview))
        }
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<QuotaTimelineEntry>) -> Void) {
        let now = Date()
        let entry: QuotaTimelineEntry
        if let cache = SharedCacheReader.load() {
            entry = QuotaTimelineEntry(
                date: now,
                antigravity: cache.antigravity,
                codex: cache.codex,
                lastUpdated: cache.lastUpdated,
                isPlaceholder: false
            )
        } else {
            entry = QuotaTimelineEntry(
                date: now,
                antigravity: nil,
                codex: nil,
                lastUpdated: nil,
                isPlaceholder: false
            )
        }
        let nextRefresh = now.addingTimeInterval(180)
        completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
    }

    static func sampleEntry(date: Date, isPlaceholder: Bool) -> QuotaTimelineEntry {
        let ag = AntigravitySnapshot(
            planType: "pro",
            groups: [
                AntigravityGroupQuota(
                    name: "Gemini Models",
                    displayTitle: "Gemini",
                    subtitle: "Gemini 4 Neon, Carbon, Hydrogen",
                    fiveHour: QuotaWindow(label: "5h", remainingPercent: 94, resetDate: date.addingTimeInterval(4 * 3600 + 50 * 60), statusNote: nil),
                    weekly: QuotaWindow(label: "1w", remainingPercent: 73, resetDate: date.addingTimeInterval(3 * 86400 + 4 * 3600), statusNote: nil)
                ),
                AntigravityGroupQuota(
                    name: "Claude models",
                    displayTitle: "Claude",
                    subtitle: "Claude Opus 5.5, Sonnet 5.5",
                    fiveHour: QuotaWindow(label: "5h", remainingPercent: 100, resetDate: nil, statusNote: "满额"),
                    weekly: QuotaWindow(label: "1w", remainingPercent: 100, resetDate: nil, statusNote: "满额")
                )
            ],
            fetchedAt: date,
            errorMessage: nil
        )
        let cx = CodexSnapshot(
            planType: "pro",
            fiveHour: QuotaWindow(label: "5h", remainingPercent: nil, resetDate: nil, statusNote: "未限制"),
            weekly: QuotaWindow(label: "1w", remainingPercent: 96, resetDate: date.addingTimeInterval(6 * 86400 + 14 * 3600), statusNote: nil),
            creditsBalance: 62408,
            hasCredits: true,
            unlimitedCredits: false,
            fetchedAt: date,
            errorMessage: nil
        )
        return QuotaTimelineEntry(date: date, antigravity: ag, codex: cx, lastUpdated: date, isPlaceholder: isPlaceholder)
    }
}

// MARK: - Dual Concentric Ring Gauge (Batteries-Inspired)

private struct DualRingGauge: View {
    let theme: ProviderRingTheme
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let outerDiameter: CGFloat
    let outerStroke: CGFloat
    let innerStroke: CGFloat
    let iconSize: CGFloat

    private var innerDiameter: CGFloat {
        outerDiameter - outerStroke * 2 - 6.5
    }

    var body: some View {
        ZStack {
            // Outer Track (5h)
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
            } else {
                // Subtle dashed outer ring when 5h cap is not enforced
                Circle()
                    .stroke(
                        theme.outerStart.opacity(0.28),
                        style: StrokeStyle(lineWidth: outerStroke * 0.72, lineCap: .round, dash: [4, 5])
                    )
                    .frame(width: outerDiameter, height: outerDiameter)
            }

            // Inner Track (1w)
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
            } else {
                Circle()
                    .stroke(
                        theme.innerStart.opacity(0.25),
                        style: StrokeStyle(lineWidth: innerStroke * 0.72, lineCap: .round, dash: [3, 4])
                    )
                    .frame(width: innerDiameter, height: innerDiameter)
            }

            // Center Model Brand Mark
            BrandMarkView(brand: theme.brand, size: iconSize)
        }
        .frame(width: outerDiameter + outerStroke, height: outerDiameter + outerStroke)
    }
}

// MARK: - Widget Views

struct QuotaWidgetExtensionView: View {
    @Environment(\.widgetFamily) var family
    let entry: QuotaTimelineEntry

    var body: some View {
        Group {
            if entry.ringItems.isEmpty {
                emptyStateView
            } else if family == .systemMedium {
                mediumBatteriesStyleView
            } else {
                largeBatteriesStyleView
            }
        }
        .containerBackground(for: .widget) {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.24)
            }
        }
        .widgetURL(URL(string: "quotawidget://refresh"))
    }

    private var emptyStateView: some View {
        VStack(spacing: 6) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.white.opacity(0.8))
            Text("AI Quotas")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text("点击同步 Antigravity & Codex 额度")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(Color.white.opacity(0.65))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Medium Layout (Apple Batteries Style: Translucent Glass + 3 Dual Rings)

    private var mediumBatteriesStyleView: some View {
        VStack(spacing: 6) {
            // Subtle top legend bar
            HStack(spacing: 5) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 5.5, height: 5.5)
                Text("外环 5h · 内环 1w")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.58))
                Spacer()
                Text(updatedString)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isStale ? Color(red: 0.98, green: 0.72, blue: 0.22) : Color.white.opacity(0.52))
                    .monospacedDigit()
            }
            .padding(.horizontal, 2)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                ForEach(entry.ringItems) { item in
                    VStack(spacing: 5) {
                        DualRingGauge(
                            theme: item.theme,
                            fiveHour: item.fiveHour,
                            weekly: item.weekly,
                            outerDiameter: 68,
                            outerStroke: 6.2,
                            innerStroke: 5.4,
                            iconSize: 20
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
                }
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Large Layout (3 Hero Dual Rings + Detailed Reset Countdowns)

    private var largeBatteriesStyleView: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 6.5, height: 6.5)
                Text("AI Quotas")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.92))
                Text("外环 5h · 内环 1w")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(Color.white.opacity(0.50))
                Spacer()
                Text(updatedString)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(isStale ? Color(red: 0.98, green: 0.72, blue: 0.22) : Color.white.opacity(0.55))
                    .monospacedDigit()
            }

            // Hero Dual Ring Row
            HStack(spacing: 8) {
                ForEach(entry.ringItems) { item in
                    VStack(spacing: 6) {
                        DualRingGauge(
                            theme: item.theme,
                            fiveHour: item.fiveHour,
                            weekly: item.weekly,
                            outerDiameter: 74,
                            outerStroke: 6.8,
                            innerStroke: 5.8,
                            iconSize: 22
                        )

                        HStack(spacing: 4) {
                            Text(item.theme.title)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(Color.white.opacity(0.92))
                                .lineLimit(1)
                            if let badge = item.badgeText {
                                Text(badge)
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundStyle(item.theme.outerStart)
                                    .padding(.horizontal, 4.5)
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
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)

            // Crisp Translucent Detail Rows
            VStack(spacing: 7) {
                ForEach(entry.ringItems) { item in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(item.theme.outerStart)
                            .frame(width: 3, height: 26)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(item.theme.title)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.92))
                                if let badge = item.badgeText {
                                    Text(badge)
                                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(item.theme.outerStart)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(item.theme.outerStart.opacity(0.18)))
                                }
                            }
                            if item.id == "codex", let cr = entry.codex?.formattedCredits {
                                Text("积分余额 \(cr)")
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.48))
                                    .monospacedDigit()
                            } else {
                                Text("Antigravity")
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.48))
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 4) {
                                Circle().fill(item.theme.outerStart).frame(width: 5, height: 5)
                                Text("5h \(item.fiveHour.formattedPercent)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.88))
                                Text(item.fiveHour.formattedResetCountdown(now: entry.date))
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                            HStack(spacing: 4) {
                                Circle().fill(item.theme.innerStart).frame(width: 5, height: 5)
                                Text("1w \(item.weekly.formattedPercent)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.88))
                                Text(item.weekly.formattedResetCountdown(now: entry.date))
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(Color.white.opacity(0.55))
                            }
                        }
                        .monospacedDigit()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.white.opacity(0.07))
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var isStale: Bool {
        guard let last = entry.lastUpdated else { return true }
        return entry.date.timeIntervalSince(last) > 15 * 60
    }

    private var statusDotColor: Color {
        isStale ? Color(red: 0.98, green: 0.72, blue: 0.22) : Color(red: 0.22, green: 0.92, blue: 0.56)
    }

    private var updatedString: String {
        guard let last = entry.lastUpdated else { return "点击同步" }
        let df = DateFormatter()
        if Calendar.current.isDate(last, inSameDayAs: entry.date) {
            df.dateFormat = "HH:mm"
            let timeStr = df.string(from: last)
            return isStale ? "待刷新 \(timeStr)" : timeStr
        } else {
            df.dateFormat = "MM/dd HH:mm"
            return "旧 \(df.string(from: last))"
        }
    }
}

// MARK: - Widget Entry Point

struct AIQuotasWidget: Widget {
    let kind: String = "com.local.quotawidget.widget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: QuotaTimelineProvider()) { entry in
            QuotaWidgetExtensionView(entry: entry)
        }
        .configurationDisplayName("AI Quotas")
        .description("半透明双圆环展示 Antigravity (Gemini / Claude) 与 Codex 的 5h 和 1w 剩余订阅额度。")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

@main
struct AIQuotasWidgetBundle: WidgetBundle {
    var body: some Widget {
        AIQuotasWidget()
    }
}
