import Foundation
import SwiftUI

// MARK: - Window Quota Data

struct QuotaWindow: Identifiable, Equatable, Codable {
    var id: String { label }
    let label: String                   // "5h" or "1w"
    let remainingPercent: Double?       // 0...100, nil if not enforced / unavailable
    let resetDate: Date?                // nil if untouched (epoch 0) or not applicable
    let statusNote: String?             // e.g. "满额", "未限制"
    let windowDurationSeconds: TimeInterval?

    init(
        label: String,
        remainingPercent: Double?,
        resetDate: Date?,
        statusNote: String?,
        windowDurationSeconds: TimeInterval? = nil
    ) {
        self.label = label
        self.remainingPercent = remainingPercent
        self.resetDate = resetDate
        self.statusNote = statusNote
        self.windowDurationSeconds = windowDurationSeconds
    }

    var effectiveWindowDuration: TimeInterval {
        if let d = windowDurationSeconds, d > 0 {
            return d
        }
        return label.lowercased() == "5h" ? 5 * 3600 : 7 * 86_400
    }

    /// Fraction of the window time remaining in 0...1 (1.0 when window just started, shrinks toward 0.0 at resetDate).
    /// Drawn as a radial pace tick on the same scale as remaining quota:
    /// quota arc past the tick = safe pace; quota arc behind the tick = burning faster than reset pace.
    func timeRemainingFraction(now: Date = Date()) -> Double? {
        guard let reset = resetDate else { return nil }
        let total = effectiveWindowDuration
        guard total > 0 else { return nil }
        let remaining = reset.timeIntervalSince(now)
        if remaining <= 0 {
            return 0.0
        }
        return min(max(remaining / total, 0.0), 1.0)
    }

    var clampedFraction: Double {
        guard let pct = remainingPercent else { return 0 }
        return min(max(pct / 100.0, 0.0), 1.0)
    }

    var formattedPercent: String {
        guard let pct = remainingPercent else { return "—" }
        let rounded = Int(pct.rounded())
        return "\(rounded)%"
    }

    func formattedResetCountdown(now: Date = Date(), compact: Bool = false) -> String {
        if let note = statusNote, remainingPercent == nil {
            return compact ? "—" : note
        }
        guard let reset = resetDate else {
            if let pct = remainingPercent, pct >= 99.9 {
                return "满额"
            }
            return statusNote ?? "—"
        }
        let remaining = reset.timeIntervalSince(now)
        if remaining <= 0 {
            if let pct = remainingPercent, pct >= 99.9 {
                return "满额"
            }
            return compact ? "重置" : "即将重置"
        }
        return Self.formatDuration(remaining, compact: compact)
    }

    func formattedResetWallClock(now: Date = Date()) -> String? {
        guard let reset = resetDate else { return nil }
        let df = DateFormatter()
        if Calendar.current.isDate(reset, inSameDayAs: now) {
            df.dateFormat = "今天 HH:mm"
        } else {
            df.dateFormat = "MM/dd HH:mm"
        }
        return df.string(from: reset)
    }

    static func formatDuration(_ seconds: TimeInterval, compact: Bool = false) -> String {
        let totalMinutes = max(1, Int(ceil(seconds / 60.0)))
        let days = totalMinutes / (60 * 24)
        let hours = (totalMinutes % (60 * 24)) / 60
        let minutes = totalMinutes % 60
        let sep = compact ? "" : " "

        if days > 0 {
            return hours > 0 ? "\(days)d\(sep)\(hours)h" : "\(days)d"
        } else if hours > 0 {
            return minutes > 0 ? "\(hours)h\(sep)\(minutes)m" : "\(hours)h"
        } else {
            return "\(minutes)m"
        }
    }

    var healthColor: Color {
        guard let pct = remainingPercent else {
            return Color.secondary.opacity(0.45)
        }
        if pct >= 50 {
            return Color(red: 0.20, green: 0.82, blue: 0.56) // Emerald
        } else if pct >= 20 {
            return Color(red: 0.98, green: 0.72, blue: 0.22) // Amber
        } else {
            return Color(red: 0.98, green: 0.36, blue: 0.36) // Coral Red
        }
    }
}

// MARK: - Antigravity Models

struct AntigravityGroupQuota: Identifiable, Equatable, Codable {
    var id: String { name }
    let name: String
    let displayTitle: String
    let subtitle: String?
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
}

struct AntigravitySnapshot: Equatable, Codable {
    let planType: String?
    let groups: [AntigravityGroupQuota]
    let fetchedAt: Date
    let errorMessage: String?

    init(planType: String? = "pro", groups: [AntigravityGroupQuota], fetchedAt: Date, errorMessage: String?) {
        self.planType = planType
        self.groups = groups
        self.fetchedAt = fetchedAt
        self.errorMessage = errorMessage
    }

    var formattedPlan: String? {
        guard let plan = planType, !plan.isEmpty else { return nil }
        return plan.uppercased()
    }

    var primaryFiveHourPercent: Int? {
        guard let pct = groups.first?.fiveHour.remainingPercent else { return nil }
        return Int(pct.rounded())
    }

    var primaryWeeklyPercent: Int? {
        guard let pct = groups.first?.weekly.remainingPercent else { return nil }
        return Int(pct.rounded())
    }
}

// MARK: - Codex Models

struct CodexSnapshot: Equatable, Codable {
    let planType: String?
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let creditsBalance: Double?
    let hasCredits: Bool
    let unlimitedCredits: Bool
    let fetchedAt: Date
    let errorMessage: String?

    var formattedPlan: String? {
        guard let plan = planType, !plan.isEmpty else { return nil }
        return plan.uppercased()
    }

    var formattedCredits: String? {
        if unlimitedCredits { return "Unlimited" }
        guard hasCredits, let bal = creditsBalance else { return nil }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = 0
        let str = formatter.string(from: NSNumber(value: bal)) ?? "\(Int(bal))"
        return "\(str) cr"
    }

    var headlinePercent: Int? {
        if let five = fiveHour.remainingPercent {
            return Int(five.rounded())
        }
        if let week = weekly.remainingPercent {
            return Int(week.rounded())
        }
        return nil
    }
}

// MARK: - Ark Connector / ByteCloud Agent Plan Models

struct ArkSnapshot: Equatable, Codable {
    let plan: String?
    let edition: String?
    let currency: String
    let quotaAmount: Double?
    let usedAmount: Double?
    let remainingAmount: Double?
    let boosterRemaining: Double?
    let shortWindow: QuotaWindow        // 5h if present, otherwise unrestricted
    let mainWindow: QuotaWindow         // monthly (1m) or primary window
    let fetchedAt: Date
    let errorMessage: String?

    var formattedBadge: String? {
        if let p = plan?.lowercased() {
            if p.contains("team") { return "TEAM" }
            if p.contains("pro") { return "PRO" }
        }
        if let e = edition, !e.isEmpty {
            return e.prefix(4).uppercased()
        }
        return "PLAN"
    }

    var formattedBalanceSummary: String? {
        guard let rem = remainingAmount else { return nil }
        let symbol = currency.uppercased() == "USD" ? "$" : "\(currency) "
        if let total = quotaAmount, total > 0 {
            return String(format: "%@%.1f / %@%.0f", symbol, rem, symbol, total)
        }
        return String(format: "%@%.1f", symbol, rem)
    }

    var formattedShortBalance: String? {
        guard let rem = remainingAmount else { return nil }
        let symbol = currency.uppercased() == "USD" ? "$" : ""
        if rem >= 100 {
            return String(format: "%@%.0f", symbol, rem)
        }
        return String(format: "%@%.1f", symbol, rem)
    }

    var formattedBooster: String? {
        guard let b = boosterRemaining, b > 0.001 else { return nil }
        let symbol = currency.uppercased() == "USD" ? "$" : "\(currency) "
        return String(format: "+%@%.1f", symbol, b)
    }

    var headlinePercent: Int? {
        if let pct = mainWindow.remainingPercent {
            return Int(pct.rounded())
        }
        if let pct = shortWindow.remainingPercent {
            return Int(pct.rounded())
        }
        return nil
    }
}

// MARK: - App Preferences

enum WidgetPinMode: String, CaseIterable, Identifiable {
    case desktop
    case floating
    case normal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .desktop: return "贴在桌面"
        case .floating: return "置顶悬浮"
        case .normal: return "普通窗口"
        }
    }

    var symbolName: String {
        switch self {
        case .desktop: return "macwindow.on.rectangle"
        case .floating: return "pin.fill"
        case .normal: return "macwindow"
        }
    }
}

enum WidgetAppearance: String, CaseIterable, Identifiable {
    case system
    case dark
    case light

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .dark: return "深色"
        case .light: return "浅色"
        }
    }
}

enum DashboardTab: String, CaseIterable, Identifiable {
    case overview
    case widget
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return "额度总览"
        case .widget: return "桌面小组件"
        case .settings: return "同步与偏好"
        }
    }

    var symbolName: String {
        switch self {
        case .overview: return "gauge.with.dots.needle.67percent"
        case .widget: return "rectangle.3.group"
        case .settings: return "gearshape"
        }
    }
}
