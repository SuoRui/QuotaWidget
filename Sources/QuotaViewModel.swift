import Foundation
import Combine
import WidgetKit

@MainActor
final class QuotaViewModel: ObservableObject {
    @Published var antigravity: AntigravitySnapshot?
    @Published var codex: CodexSnapshot?
    @Published var ark: ArkSnapshot?
    @Published var isRefreshing: Bool = false
    @Published var isHoveringCard: Bool = false
    @Published var selectedTab: DashboardTab = .overview
    @Published var lastUpdated: Date?
    @Published var nowTick: Date = Date()

    // Persisted Preferences
    @Published var pinMode: WidgetPinMode {
        didSet {
            UserDefaults.standard.set(pinMode.rawValue, forKey: Keys.pinMode)
            onPinModeChanged?(pinMode)
        }
    }

    @Published var appearance: WidgetAppearance {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: Keys.appearance)
            onAppearanceChanged?(appearance)
        }
    }

    @Published var isPositionLocked: Bool {
        didSet {
            UserDefaults.standard.set(isPositionLocked, forKey: Keys.isPositionLocked)
            onLockChanged?(isPositionLocked)
        }
    }

    @Published var refreshIntervalSeconds: Int {
        didSet {
            UserDefaults.standard.set(refreshIntervalSeconds, forKey: Keys.refreshInterval)
            restartAutoRefreshTimer()
        }
    }

    @Published var showMenuBarIcon: Bool {
        didSet {
            UserDefaults.standard.set(showMenuBarIcon, forKey: Keys.showMenuBarIcon)
            onShowMenuBarIconChanged?(showMenuBarIcon)
        }
    }

    @Published var showMenuBarText: Bool {
        didSet {
            UserDefaults.standard.set(showMenuBarText, forKey: Keys.showMenuBarText)
            onSummaryUpdated?()
        }
    }

    @Published var showFloatingWidget: Bool {
        didSet {
            UserDefaults.standard.set(showFloatingWidget, forKey: Keys.isVisible)
            onShowFloatingWidgetChanged?(showFloatingWidget)
        }
    }

    @Published var antigravityPlanTier: String {
        didSet {
            UserDefaults.standard.set(antigravityPlanTier, forKey: Keys.antigravityPlanTier)
            if let prev = antigravity {
                antigravity = AntigravitySnapshot(
                    planType: antigravityPlanTier,
                    groups: prev.groups,
                    fetchedAt: prev.fetchedAt,
                    errorMessage: prev.errorMessage
                )
                saveCache()
            }
        }
    }

    @Published var showArkQuota: Bool {
        didSet {
            UserDefaults.standard.set(showArkQuota, forKey: Keys.showArkQuota)
            saveCache()
            onSummaryUpdated?()
        }
    }

    @Published var launchAtLogin: Bool {
        didSet {
            LaunchAgentManager.setEnabled(launchAtLogin)
        }
    }

    var onPinModeChanged: ((WidgetPinMode) -> Void)?
    var onAppearanceChanged: ((WidgetAppearance) -> Void)?
    var onLockChanged: ((Bool) -> Void)?
    var onShowMenuBarIconChanged: ((Bool) -> Void)?
    var onShowFloatingWidgetChanged: ((Bool) -> Void)?
    var onSummaryUpdated: (() -> Void)?

    private var refreshTimer: Timer?
    private var tickTimer: Timer?
    private var activeRefreshTask: Task<Void, Never>?

    private enum Keys {
        static let pinMode = "QuotaWidget.pinMode"
        static let appearance = "QuotaWidget.appearance"
        static let isPositionLocked = "QuotaWidget.isPositionLocked"
        static let refreshInterval = "QuotaWidget.refreshInterval"
        static let showMenuBarIcon = "QuotaWidget.showMenuBarIcon"
        static let showMenuBarText = "QuotaWidget.showMenuBarText"
        static let isVisible = "QuotaWidget.isVisible"
        static let antigravityPlanTier = "QuotaWidget.antigravityPlanTier"
        static let showArkQuota = "QuotaWidget.showArkQuota"
    }

    private struct DiskCache: Codable {
        let antigravity: AntigravitySnapshot?
        let codex: CodexSnapshot?
        let ark: ArkSnapshot?
        let lastUpdated: Date?
    }

    init() {
        let defaults = UserDefaults.standard
        self.pinMode = WidgetPinMode(rawValue: defaults.string(forKey: Keys.pinMode) ?? "") ?? .desktop
        self.appearance = WidgetAppearance(rawValue: defaults.string(forKey: Keys.appearance) ?? "") ?? .system
        self.isPositionLocked = defaults.bool(forKey: Keys.isPositionLocked)
        let savedInterval = defaults.integer(forKey: Keys.refreshInterval)
        self.refreshIntervalSeconds = savedInterval > 0 ? savedInterval : 180
        if defaults.object(forKey: Keys.showMenuBarIcon) == nil {
            self.showMenuBarIcon = true
        } else {
            self.showMenuBarIcon = defaults.bool(forKey: Keys.showMenuBarIcon)
        }
        if defaults.object(forKey: Keys.showMenuBarText) == nil {
            self.showMenuBarText = true
        } else {
            self.showMenuBarText = defaults.bool(forKey: Keys.showMenuBarText)
        }
        if defaults.object(forKey: Keys.isVisible) == nil {
            self.showFloatingWidget = true
        } else {
            self.showFloatingWidget = defaults.bool(forKey: Keys.isVisible)
        }
        self.antigravityPlanTier = defaults.string(forKey: Keys.antigravityPlanTier) ?? "pro"
        if defaults.object(forKey: Keys.showArkQuota) == nil {
            self.showArkQuota = true
        } else {
            self.showArkQuota = defaults.bool(forKey: Keys.showArkQuota)
        }
        self.launchAtLogin = LaunchAgentManager.isEnabled()

        loadCache()
        startTimers()
    }

    func refreshNow() {
        guard !isRefreshing else { return }
        isRefreshing = true
        activeRefreshTask?.cancel()
        activeRefreshTask = Task { [weak self] in
            guard let self = self else { return }
            let tier = self.antigravityPlanTier
            let fetchArk = self.showArkQuota
            async let agResult = AntigravityFetcher.fetch(preferredPlanTier: tier)
            async let cxResult = CodexFetcher.fetch()
            async let arkResult: ArkSnapshot? = fetchArk ? ArkFetcher.fetch() : nil

            let (newAg, newCx, newArk) = await (agResult, cxResult, arkResult)

            // Preserve last good groups if transient error occurs, while surfacing error message
            if newAg.errorMessage == nil || self.antigravity == nil {
                self.antigravity = newAg
            } else if let prev = self.antigravity {
                self.antigravity = AntigravitySnapshot(
                    planType: prev.planType ?? tier,
                    groups: prev.groups,
                    fetchedAt: prev.fetchedAt,
                    errorMessage: newAg.errorMessage
                )
            }

            if newCx.errorMessage == nil || self.codex == nil {
                self.codex = newCx
            } else if let prev = self.codex {
                self.codex = CodexSnapshot(
                    planType: prev.planType,
                    fiveHour: prev.fiveHour,
                    weekly: prev.weekly,
                    creditsBalance: prev.creditsBalance,
                    hasCredits: prev.hasCredits,
                    unlimitedCredits: prev.unlimitedCredits,
                    fetchedAt: prev.fetchedAt,
                    errorMessage: newCx.errorMessage
                )
            }

            if let newArk = newArk {
                if newArk.errorMessage == nil || self.ark == nil {
                    self.ark = newArk
                } else if let prev = self.ark {
                    self.ark = ArkSnapshot(
                        plan: prev.plan,
                        edition: prev.edition,
                        currency: prev.currency,
                        quotaAmount: prev.quotaAmount,
                        usedAmount: prev.usedAmount,
                        remainingAmount: prev.remainingAmount,
                        boosterRemaining: prev.boosterRemaining,
                        shortWindow: prev.shortWindow,
                        mainWindow: prev.mainWindow,
                        fetchedAt: prev.fetchedAt,
                        errorMessage: newArk.errorMessage
                    )
                }
            } else if !fetchArk {
                self.ark = nil
            }

            self.lastUpdated = Date()
            self.nowTick = Date()
            self.isRefreshing = false
            self.saveCache()
            self.onSummaryUpdated?()
        }
    }

    func cyclePinMode() {
        switch pinMode {
        case .desktop: pinMode = .floating
        case .floating: pinMode = .desktop
        case .normal: pinMode = .desktop
        }
    }

    var relativeUpdatedText: String {
        guard let last = lastUpdated else {
            return isRefreshing ? "同步中..." : "等待刷新"
        }
        let elapsed = Int(nowTick.timeIntervalSince(last))
        if elapsed < 15 {
            return "刚刚"
        } else if elapsed < 60 {
            return "\(elapsed)s 前"
        } else if elapsed < 3600 {
            return "\(elapsed / 60)m 前"
        } else {
            return "\(elapsed / 3600)h 前"
        }
    }

    var menuBarSummaryTitle: String {
        guard showMenuBarText else { return "" }
        let agStr: String
        if let p = antigravity?.primaryFiveHourPercent {
            agStr = "AG \(p)%"
        } else if let w = antigravity?.primaryWeeklyPercent {
            agStr = "AG \(w)%"
        } else {
            agStr = "AG --"
        }

        let cxStr: String
        if let p = codex?.headlinePercent {
            cxStr = "CX \(p)%"
        } else {
            cxStr = "CX --"
        }

        if showArkQuota, let arkPct = ark?.headlinePercent {
            return " \(agStr) · \(cxStr) · AK \(arkPct)%"
        }
        return " \(agStr) · \(cxStr)"
    }

    private func startTimers() {
        restartAutoRefreshTimer()
        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.nowTick = Date()
            }
        }
    }

    private func restartAutoRefreshTimer() {
        refreshTimer?.invalidate()
        let interval = TimeInterval(max(60, refreshIntervalSeconds))
        refreshTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshNow()
            }
        }
    }

    private static var cacheURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("QuotaWidget", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("cache.json")
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: Self.cacheURL),
              let cached = try? JSONDecoder().decode(DiskCache.self, from: data) else {
            return
        }
        self.antigravity = cached.antigravity
        self.codex = cached.codex
        self.ark = self.showArkQuota ? cached.ark : nil
        self.lastUpdated = cached.lastUpdated
    }

    func forceReloadSystemWidget() {
        saveCache()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func saveCache() {
        let cache = DiskCache(
            antigravity: antigravity,
            codex: codex,
            ark: showArkQuota ? ark : nil,
            lastUpdated: lastUpdated
        )
        if let data = try? JSONEncoder().encode(cache) {
            try? data.write(to: Self.cacheURL, options: .atomic)
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}

// MARK: - LaunchAgent Helper (Launch at Login without Xcode / SMAppService bundle signing issues)

enum LaunchAgentManager {
    private static let label = "com.local.quotawidget"

    private static var plistURL: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents", isDirectory: true)
        return dir.appendingPathComponent("\(label).plist")
    }

    static func isEnabled() -> Bool {
        FileManager.default.fileExists(atPath: plistURL.path)
    }

    static func setEnabled(_ enabled: Bool) {
        let fm = FileManager.default
        if !enabled {
            try? fm.removeItem(at: plistURL)
            return
        }
        let dir = plistURL.deletingLastPathComponent()
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let executablePath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]
        let plist: [String: Any] = [
            "Label": label,
            "ProgramArguments": [executablePath, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false
        ]
        if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            try? data.write(to: plistURL, options: .atomic)
        }
    }
}
