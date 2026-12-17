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
    let outerStart: Color       // 5h ring
    let outerEnd: Color
    let innerStart: Color       // 1w ring
    let innerEnd: Color
    let lightOuterText: Color   // High-contrast 5h label & badge in Light Mode
    let lightInnerText: Color   // High-contrast 1w label in Light Mode

    func outerLabelColor(for scheme: ColorScheme) -> Color {
        scheme == .dark ? outerStart : lightOuterText
    }

    func innerLabelColor(for scheme: ColorScheme) -> Color {
        scheme == .dark ? innerStart : lightInnerText
    }

    static let antigravityGemini = ProviderRingTheme(
        title: "Gemini",
        brand: .gemini,
        outerStart: Color(red: 0.20, green: 0.76, blue: 1.00),
        outerEnd: Color(red: 0.22, green: 0.48, blue: 0.98),
        innerStart: Color(red: 0.52, green: 0.44, blue: 0.98),
        innerEnd: Color(red: 0.40, green: 0.30, blue: 0.92),
        lightOuterText: Color(red: 0.02, green: 0.50, blue: 0.86),
        lightInnerText: Color(red: 0.34, green: 0.24, blue: 0.84)
    )

    static let antigravityClaude = ProviderRingTheme(
        title: "Claude",
        brand: .claude,
        outerStart: Color(red: 0.99, green: 0.72, blue: 0.18),
        outerEnd: Color(red: 0.96, green: 0.52, blue: 0.12),
        innerStart: Color(red: 0.98, green: 0.44, blue: 0.32),
        innerEnd: Color(red: 0.90, green: 0.30, blue: 0.26),
        lightOuterText: Color(red: 0.80, green: 0.46, blue: 0.02),
        lightInnerText: Color(red: 0.82, green: 0.26, blue: 0.18)
    )

    static let codex = ProviderRingTheme(
        title: "Codex",
        brand: .codex,
        outerStart: Color(red: 0.18, green: 0.86, blue: 0.52),
        outerEnd: Color(red: 0.10, green: 0.72, blue: 0.46),
        innerStart: Color(red: 0.14, green: 0.78, blue: 0.72),
        innerEnd: Color(red: 0.06, green: 0.62, blue: 0.68),
        lightOuterText: Color(red: 0.04, green: 0.58, blue: 0.36),
        lightInnerText: Color(red: 0.04, green: 0.52, blue: 0.56)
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
        if let cache = SharedCacheReader.load() {
            // Emit entries every 5 minutes for the next hour so the clockwise reset arc
            // and countdown labels advance smoothly even between CLI syncs.
            var entries: [QuotaTimelineEntry] = []
            for step in 0..<12 {
                let entryDate = now.addingTimeInterval(TimeInterval(step * 300))
                entries.append(QuotaTimelineEntry(
                    date: entryDate,
                    antigravity: cache.antigravity,
                    codex: cache.codex,
                    lastUpdated: cache.lastUpdated,
                    isPlaceholder: false
                ))
            }
            let nextRefresh = now.addingTimeInterval(180)
            completion(Timeline(entries: entries, policy: .after(nextRefresh)))
        } else {
            let entry = QuotaTimelineEntry(
                date: now,
                antigravity: nil,
                codex: nil,
                lastUpdated: nil,
                isPlaceholder: false
            )
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(180))))
        }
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
    @Environment(\.colorScheme) private var colorScheme
    let theme: ProviderRingTheme
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let now: Date
    let outerDiameter: CGFloat
    let outerStroke: CGFloat
    let innerStroke: CGFloat
    let iconSize: CGFloat

    private var innerDiameter: CGFloat {
        outerDiameter - outerStroke * 2 - 6.5
    }

    private var trackColor: Color {
        Color.primary.opacity(colorScheme == .dark ? 0.13 : 0.08)
    }

    private var innerTrackColor: Color {
        Color.primary.opacity(colorScheme == .dark ? 0.11 : 0.075)
    }

    var body: some View {
        ZStack {
            // Outer Ring (5h): Base Track + Translucent Clockwise Reset Arc + Solid Remaining Arc
            ringLayer(
                window: fiveHour,
                diameter: outerDiameter,
                stroke: outerStroke,
                track: trackColor,
                startColor: theme.outerStart,
                endColor: theme.outerEnd,
                accentLabel: theme.outerLabelColor(for: colorScheme),
                dash: [4, 5],
                shadowRadius: 3
            )

            // Inner Ring (1w): Base Track + Translucent Clockwise Reset Arc + Solid Remaining Arc
            ringLayer(
                window: weekly,
                diameter: innerDiameter,
                stroke: innerStroke,
                track: innerTrackColor,
                startColor: theme.innerStart,
                endColor: theme.innerEnd,
                accentLabel: theme.innerLabelColor(for: colorScheme),
                dash: [3, 4],
                shadowRadius: 2.5
            )

            // Center Model Brand Mark
            BrandMarkView(brand: theme.brand, size: iconSize)
        }
        .frame(width: outerDiameter + outerStroke, height: outerDiameter + outerStroke)
    }

    @ViewBuilder
    private func ringLayer(
        window: QuotaWindow,
        diameter: CGFloat,
        stroke: CGFloat,
        track: Color,
        startColor: Color,
        endColor: Color,
        accentLabel: Color,
        dash: [CGFloat],
        shadowRadius: CGFloat
    ) -> some View {
        let resetProgress = window.resetElapsedFraction(now: now)

        if window.remainingPercent != nil {
            // 1. Base track
            Circle()
                .stroke(track, lineWidth: stroke)
                .frame(width: diameter, height: diameter)

            // 2. Semi-transparent clockwise reset countdown arc (fills track toward 12 o'clock reset)
            if let elapsed = resetProgress, elapsed > 0.005 {
                Circle()
                    .trim(from: 0, to: min(elapsed, 1.0))
                    .stroke(
                        accentLabel.opacity(colorScheme == .dark ? 0.30 : 0.24),
                        style: StrokeStyle(lineWidth: stroke, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: diameter, height: diameter)
            }

            // 3. Solid remaining quota arc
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

            // 4. Translucent inner sweep overlay + leading clock dot so reset progress stays visible
            // even when elapsed < remaining (e.g. 90% quota left, 35% of window elapsed).
            if let elapsed = resetProgress, elapsed > 0.005 {
                Circle()
                    .trim(from: 0, to: min(elapsed, 1.0))
                    .stroke(
                        (colorScheme == .dark ? Color.white : Color.black).opacity(colorScheme == .dark ? 0.24 : 0.16),
                        style: StrokeStyle(lineWidth: max(1.6, stroke * 0.32), lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .frame(width: diameter, height: diameter)

                resetLeadingMarker(elapsed: elapsed, radius: diameter / 2.0, stroke: stroke)
            }
        } else {
            // Subtle dashed ring when window limit is not enforced
            Circle()
                .stroke(
                    accentLabel.opacity(colorScheme == .dark ? 0.30 : 0.36),
                    style: StrokeStyle(lineWidth: stroke * 0.72, lineCap: .round, dash: dash)
                )
                .frame(width: diameter, height: diameter)
        }
    }

    private func resetLeadingMarker(elapsed: Double, radius: CGFloat, stroke: CGFloat) -> some View {
        let angle = -Double.pi / 2.0 + 2.0 * Double.pi * min(max(elapsed, 0.0), 1.0)
        let x = CGFloat(cos(angle)) * radius
        let y = CGFloat(sin(angle)) * radius
        let dotSize = max(3.6, stroke * 0.64)

        return Circle()
            .fill(colorScheme == .dark ? Color.white.opacity(0.95) : Color.white)
            .overlay(
                Circle()
                    .stroke(
                        colorScheme == .dark ? Color.black.opacity(0.45) : Color.black.opacity(0.35),
                        lineWidth: 0.8
                    )
            )
            .frame(width: dotSize, height: dotSize)
            .offset(x: x, y: y)
    }
}

// MARK: - Widget Views

struct QuotaWidgetExtensionView: View {
    @Environment(\.widgetFamily) var family
    @Environment(\.colorScheme) var colorScheme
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
        .containerBackground(.ultraThinMaterial, for: .widget)
        .widgetURL(URL(string: "quotawidget://refresh"))
    }

    private var emptyStateView: some View {
        VStack(spacing: 6) {
            Image(systemName: "gauge.with.dots.needle.67percent")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("AI Quotas")
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            Text("点击同步 Antigravity & Codex 额度")
                .font(.system(size: 11, design: .rounded))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Medium Layout (Apple Batteries Style: 3 Dual Rings)

    private var mediumBatteriesStyleView: some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 5.5, height: 5.5)
                Text("外环 5h · 内环 1w · 淡弧=重置进度")
                    .font(.system(size: 9, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text(updatedString)
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(isStale ? Color(red: 0.90, green: 0.56, blue: 0.08) : Color.secondary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 2)

            Spacer(minLength: 0)

            HStack(spacing: 8) {
                ForEach(entry.ringItems) { item in
                    let outerTint = item.theme.outerLabelColor(for: colorScheme)
                    let innerTint = item.theme.innerLabelColor(for: colorScheme)

                    VStack(spacing: 3.5) {
                        DualRingGauge(
                            theme: item.theme,
                            fiveHour: item.fiveHour,
                            weekly: item.weekly,
                            now: entry.date,
                            outerDiameter: 62,
                            outerStroke: 5.8,
                            innerStroke: 5.0,
                            iconSize: 18
                        )

                        HStack(spacing: 4) {
                            Text(item.theme.title)
                                .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if let badge = item.badgeText {
                                Text(badge)
                                    .font(.system(size: 7.5, weight: .bold, design: .rounded))
                                    .foregroundStyle(outerTint)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 0.8)
                                    .background(Capsule().fill(outerTint.opacity(colorScheme == .dark ? 0.20 : 0.14)))
                            }
                        }

                        HStack(spacing: 3) {
                            Text(item.fiveHour.formattedPercent)
                                .foregroundStyle(item.fiveHour.remainingPercent == nil ? Color.secondary.opacity(0.65) : outerTint)
                            Text("/")
                                .foregroundStyle(Color.secondary.opacity(0.45))
                            Text(item.weekly.formattedPercent)
                                .foregroundStyle(item.weekly.remainingPercent == nil ? Color.secondary.opacity(0.65) : innerTint)
                        }
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)

                        Text("\(item.fiveHour.formattedResetCountdown(now: entry.date, compact: true)) · \(item.weekly.formattedResetCountdown(now: entry.date, compact: true))")
                            .font(.system(size: 8.5, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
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
                    .foregroundStyle(.primary)
                Text("外环 5h · 内环 1w · 淡弧=重置进度")
                    .font(.system(size: 9.5, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text(updatedString)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(isStale ? Color(red: 0.90, green: 0.56, blue: 0.08) : Color.secondary)
                    .monospacedDigit()
            }

            // Hero Dual Ring Row
            HStack(spacing: 8) {
                ForEach(entry.ringItems) { item in
                    let outerTint = item.theme.outerLabelColor(for: colorScheme)
                    let innerTint = item.theme.innerLabelColor(for: colorScheme)

                    VStack(spacing: 6) {
                        DualRingGauge(
                            theme: item.theme,
                            fiveHour: item.fiveHour,
                            weekly: item.weekly,
                            now: entry.date,
                            outerDiameter: 74,
                            outerStroke: 6.8,
                            innerStroke: 5.8,
                            iconSize: 22
                        )

                        HStack(spacing: 4) {
                            Text(item.theme.title)
                                .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if let badge = item.badgeText {
                                Text(badge)
                                    .font(.system(size: 8, weight: .bold, design: .rounded))
                                    .foregroundStyle(outerTint)
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(outerTint.opacity(colorScheme == .dark ? 0.20 : 0.14)))
                            }
                        }

                        HStack(spacing: 3) {
                            Text(item.fiveHour.formattedPercent)
                                .foregroundStyle(item.fiveHour.remainingPercent == nil ? Color.secondary.opacity(0.65) : outerTint)
                            Text("/")
                                .foregroundStyle(Color.secondary.opacity(0.45))
                            Text(item.weekly.formattedPercent)
                                .foregroundStyle(item.weekly.remainingPercent == nil ? Color.secondary.opacity(0.65) : innerTint)
                        }
                        .font(.system(size: 12.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, 4)

            // Adaptive Detail Rows
            VStack(spacing: 7) {
                ForEach(entry.ringItems) { item in
                    let outerTint = item.theme.outerLabelColor(for: colorScheme)
                    let innerTint = item.theme.innerLabelColor(for: colorScheme)

                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(outerTint)
                            .frame(width: 3, height: 26)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(item.theme.title)
                                    .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                if let badge = item.badgeText {
                                    Text(badge)
                                        .font(.system(size: 8.5, weight: .bold, design: .rounded))
                                        .foregroundStyle(outerTint)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(Capsule().fill(outerTint.opacity(colorScheme == .dark ? 0.18 : 0.14)))
                                }
                            }
                            if item.id == "codex", let cr = entry.codex?.formattedCredits {
                                Text("积分余额 \(cr)")
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                            } else {
                                Text("Antigravity")
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 2) {
                            HStack(spacing: 4) {
                                Circle().fill(outerTint).frame(width: 5, height: 5)
                                Text("5h \(item.fiveHour.formattedPercent)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                Text(item.fiveHour.formattedResetCountdown(now: entry.date))
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                            HStack(spacing: 4) {
                                Circle().fill(innerTint).frame(width: 5, height: 5)
                                Text("1w \(item.weekly.formattedPercent)")
                                    .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                Text(item.weekly.formattedResetCountdown(now: entry.date))
                                    .font(.system(size: 9.5, design: .rounded))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .monospacedDigit()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.primary.opacity(colorScheme == .dark ? 0.07 : 0.05))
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
