import AppKit
import Foundation

if CommandLine.arguments.contains("--test-fetch") {
    let semaphore = DispatchSemaphore(value: 0)
    Task {
        async let ag = AntigravityFetcher.fetch()
        async let cx = CodexFetcher.fetch()
        async let ak = ArkFetcher.fetch()
        let (agSnap, cxSnap, akSnap) = await (ag, cx, ak)

        print("=== Antigravity ===")
        if let err = agSnap.errorMessage {
            print("Error: \(err)")
        }
        for g in agSnap.groups {
            print("[\(g.displayTitle)] 5h=\(g.fiveHour.formattedPercent) (\(g.fiveHour.formattedResetCountdown())) | 1w=\(g.weekly.formattedPercent) (\(g.weekly.formattedResetCountdown()))")
        }

        print("=== Codex ===")
        if let err = cxSnap.errorMessage {
            print("Error: \(err)")
        }
        print("Plan=\(cxSnap.formattedPlan ?? "-") Credits=\(cxSnap.formattedCredits ?? "-")")
        print("[Codex] 5h=\(cxSnap.fiveHour.formattedPercent) (\(cxSnap.fiveHour.formattedResetCountdown())) | 1w=\(cxSnap.weekly.formattedPercent) (\(cxSnap.weekly.formattedResetCountdown()))")

        print("=== Ark Agent Plan ===")
        if let akSnap = akSnap {
            if let err = akSnap.errorMessage {
                print("Error: \(err)")
            }
            print("Plan=\(akSnap.plan ?? "-") Badge=\(akSnap.formattedBadge ?? "-") Balance=\(akSnap.formattedBalanceSummary ?? "-")")
            print("[Ark] \(akSnap.shortWindow.label)=\(akSnap.shortWindow.formattedPercent) (\(akSnap.shortWindow.formattedResetCountdown())) | \(akSnap.mainWindow.label)=\(akSnap.mainWindow.formattedPercent) (\(akSnap.mainWindow.formattedResetCountdown()))")
        } else {
            print("(byted-arkcli not installed)")
        }

        semaphore.signal()
    }
    semaphore.wait()
    exit(0)
}

// Prevent multiple GUI instances; if already running and launched interactively, open dashboard
let bundleID = Bundle.main.bundleIdentifier ?? "com.local.quotawidget"
let running = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
if running.count > 1 {
    if !CommandLine.arguments.contains("--background") {
        DistributedNotificationCenter.default().postNotificationName(
            AppDelegate.openDashboardNotification,
            object: nil,
            userInfo: nil,
            deliverImmediately: true
        )
    }
    exit(0)
}

MainActor.assumeIsolated {
    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.run()
}
