import Foundation

// MARK: - Shared Process Utilities

enum FetchError: LocalizedError {
    case binaryNotFound(String)
    case processFailed(String)
    case timeout(String)
    case invalidOutput(String)

    var errorDescription: String? {
        switch self {
        case .binaryNotFound(let name):
            return "未找到 \(name) 命令"
        case .processFailed(let msg):
            return msg
        case .timeout(let name):
            return "\(name) 查询超时"
        case .invalidOutput(let msg):
            return "解析失败: \(msg)"
        }
    }
}

enum CLIResolver {
    static var homeDir: String {
        FileManager.default.homeDirectoryForCurrentUser.path
    }

    static var defaultEnvironment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["HOME"] = homeDir
        let extraPaths = [
            "\(homeDir)/.local/bin",
            "\(homeDir)/.gemini/antigravity/bin",
            "\(homeDir)/Library/Application Support/Antigravity/bin",
            "/opt/homebrew/bin",
            "/opt/homebrew/sbin",
            "/usr/local/bin",
            "/usr/bin",
            "/bin",
            "/usr/sbin",
            "/sbin"
        ]
        let existing = env["PATH"] ?? ""
        let combined = (extraPaths + existing.split(separator: ":").map(String.init))
            .reduce(into: [String]()) { acc, item in
                if !item.isEmpty && !acc.contains(item) {
                    acc.append(item)
                }
            }
            .joined(separator: ":")
        env["PATH"] = combined
        return env
    }

    static func findBinary(named name: String, extraCandidates: [String] = []) -> String? {
        let fm = FileManager.default
        let candidates = extraCandidates + [
            "\(homeDir)/.local/bin/\(name)",
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "/usr/bin/\(name)"
        ]
        for path in candidates {
            if fm.isExecutableFile(atPath: path) {
                return path
            }
        }
        if let pathEnv = defaultEnvironment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                let candidate = "\(dir)/\(name)"
                if fm.isExecutableFile(atPath: candidate) {
                    return candidate
                }
            }
        }
        return nil
    }
}

private func parseISO8601Date(_ string: String?) -> Date? {
    guard let s = string, !s.isEmpty else { return nil }
    let withFrac = ISO8601DateFormatter()
    withFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let d = withFrac.date(from: s) {
        return d.timeIntervalSince1970 > 86400 ? d : nil
    }
    let basic = ISO8601DateFormatter()
    basic.formatOptions = [.withInternetDateTime]
    if let d = basic.date(from: s) {
        return d.timeIntervalSince1970 > 86400 ? d : nil
    }
    return nil
}

// MARK: - Antigravity Fetcher (`agy -p "/usage" --output-format json`)

struct AntigravityFetcher {
    private struct AgyCLIResponse: Decodable {
        let status: String?
        let command: CommandPayload?

        struct CommandPayload: Decodable {
            let name: String?
            let data: UsageData?
        }

        struct UsageData: Decodable {
            let groups: [Group]?
        }

        struct Group: Decodable {
            let name: String
            let description: String?
            let buckets: [Bucket]?
        }

        struct Bucket: Decodable {
            let id: String?
            let name: String?
            let window: String?
            let remaining_fraction: Double?
            let reset_time: String?
        }
    }

    static func fetch(preferredPlanTier: String = "pro", timeoutSeconds: TimeInterval = 18) async -> AntigravitySnapshot {
        let now = Date()
        guard let agyPath = CLIResolver.findBinary(
            named: "agy",
            extraCandidates: [
                "\(CLIResolver.homeDir)/.local/bin/agy",
                "\(CLIResolver.homeDir)/.gemini/antigravity/bin/agy"
            ]
        ) else {
            return AntigravitySnapshot(planType: preferredPlanTier, groups: [], fetchedAt: now, errorMessage: FetchError.binaryNotFound("agy").localizedDescription)
        }

        do {
            let output = try await runOneShotProcess(
                executablePath: agyPath,
                arguments: ["-p", "/usage", "--output-format", "json"],
                timeoutSeconds: timeoutSeconds,
                label: "Antigravity"
            )
            let groups = try parseOutput(output)
            let resolvedTier = preferredPlanTier.isEmpty ? inferPlanTier(from: groups) : preferredPlanTier
            return AntigravitySnapshot(planType: resolvedTier, groups: groups, fetchedAt: Date(), errorMessage: nil)
        } catch {
            // Fallback for newer agy versions that support `agy usage --json`
            if let fallbackOutput = try? await runOneShotProcess(
                executablePath: agyPath,
                arguments: ["usage", "--json"],
                timeoutSeconds: timeoutSeconds,
                label: "Antigravity"
            ), let groups = try? parseOutput(fallbackOutput), !groups.isEmpty {
                let resolvedTier = preferredPlanTier.isEmpty ? inferPlanTier(from: groups) : preferredPlanTier
                return AntigravitySnapshot(planType: resolvedTier, groups: groups, fetchedAt: Date(), errorMessage: nil)
            }
            return AntigravitySnapshot(planType: preferredPlanTier, groups: [], fetchedAt: Date(), errorMessage: error.localizedDescription)
        }
    }

    private static func inferPlanTier(from groups: [AntigravityGroupQuota]) -> String? {
        // Paid tiers (Google AI Pro / Ultra) expose a rolling 5h window alongside weekly limits
        let hasFiveHour = groups.contains { $0.fiveHour.remainingPercent != nil }
        return hasFiveHour ? "pro" : "free"
    }

    private static func parseOutput(_ raw: String) throws -> [AntigravityGroupQuota] {
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}") else {
            throw FetchError.invalidOutput("未返回有效 JSON")
        }
        let jsonSlice = String(raw[start...end])
        guard let data = jsonSlice.data(using: .utf8) else {
            throw FetchError.invalidOutput("编码无效")
        }

        let decoder = JSONDecoder()
        // Try standard `agy -p "/usage" --output-format json` schema first
        if let wrapped = try? decoder.decode(AgyCLIResponse.self, from: data),
           let rawGroups = wrapped.command?.data?.groups, !rawGroups.isEmpty {
            return mapGroups(rawGroups)
        }
        // Fallback: direct UsageData JSON (in case `agy usage --json` returns top-level `groups`)
        if let direct = try? decoder.decode(AgyCLIResponse.UsageData.self, from: data),
           let rawGroups = direct.groups, !rawGroups.isEmpty {
            return mapGroups(rawGroups)
        }
        throw FetchError.invalidOutput("未找到额度分组数据")
    }

    private static func mapGroups(_ rawGroups: [AgyCLIResponse.Group]) -> [AntigravityGroupQuota] {
        rawGroups.map { group in
            let buckets = group.buckets ?? []
            let fiveBucket = buckets.first {
                ($0.window?.lowercased() == "5h") || ($0.id?.lowercased().contains("5h") == true)
            }
            let weekBucket = buckets.first {
                ($0.window?.lowercased() == "weekly") || ($0.id?.lowercased().contains("weekly") == true)
            }

            let fiveWindow = buildWindow(label: "5h", bucket: fiveBucket)
            let weekWindow = buildWindow(label: "1w", bucket: weekBucket)

            return AntigravityGroupQuota(
                name: group.name,
                displayTitle: shortGroupTitle(group.name),
                subtitle: compactSubtitle(group.description),
                fiveHour: fiveWindow,
                weekly: weekWindow
            )
        }
    }

    private static func buildWindow(label: String, bucket: AgyCLIResponse.Bucket?) -> QuotaWindow {
        let duration: TimeInterval = (label == "5h") ? 5 * 3600 : 7 * 86_400
        guard let bucket = bucket, let frac = bucket.remaining_fraction else {
            return QuotaWindow(label: label, remainingPercent: nil, resetDate: nil, statusNote: "—", windowDurationSeconds: duration)
        }
        let pct = min(max(frac * 100.0, 0.0), 100.0)
        let reset = parseISO8601Date(bucket.reset_time)
        let note: String? = (reset == nil && pct >= 99.9) ? "满额" : nil
        return QuotaWindow(label: label, remainingPercent: pct, resetDate: reset, statusNote: note, windowDurationSeconds: duration)
    }

    private static func shortGroupTitle(_ name: String) -> String {
        let lower = name.lowercased()
        if lower.contains("gemini") {
            return "Gemini"
        }
        if lower.contains("claude") || lower.contains("gpt") || lower.contains("3p") {
            return "Claude"
        }
        return name
    }

    private static func compactSubtitle(_ desc: String?) -> String? {
        guard var text = desc, !text.isEmpty else { return nil }
        let prefix = "Models within this group:"
        if text.hasPrefix(prefix) {
            text = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private static func runOneShotProcess(
        executablePath: String,
        arguments: [String],
        timeoutSeconds: TimeInterval,
        label: String
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.environment = CLIResolver.defaultEnvironment

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                let lock = NSLock()
                var finished = false
                var stdoutData = Data()
                var stderrData = Data()

                let finishOnce: (Result<String, Error>) -> Void = { result in
                    lock.lock()
                    defer { lock.unlock() }
                    guard !finished else { return }
                    finished = true
                    continuation.resume(with: result)
                }

                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                do {
                    try process.run()
                } catch {
                    finishOnce(.failure(FetchError.processFailed("启动 \(label) 失败: \(error.localizedDescription)")))
                    return
                }

                let timeoutWork = DispatchWorkItem {
                    if process.isRunning {
                        process.terminate()
                    }
                    finishOnce(.failure(FetchError.timeout(label)))
                }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeoutSeconds, execute: timeoutWork)

                process.waitUntilExit()
                timeoutWork.cancel()
                group.wait()

                let outStr = String(data: stdoutData, encoding: .utf8) ?? ""
                let errStr = String(data: stderrData, encoding: .utf8) ?? ""

                if process.terminationStatus == 0 && !outStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    finishOnce(.success(outStr))
                } else {
                    let detail = errStr.split(separator: "\n").last.map(String.init) ?? "退出码 \(process.terminationStatus)"
                    finishOnce(.failure(FetchError.processFailed(detail)))
                }
            }
        }
    }
}

// MARK: - Codex Fetcher (`codex app-server` JSON-RPC `account/rateLimits/read`)

struct CodexFetcher {
    private struct RpcResponse: Decodable {
        let id: Int?
        let result: ResultPayload?
        let error: RpcError?

        struct RpcError: Decodable {
            let message: String?
        }

        struct ResultPayload: Decodable {
            let rateLimits: RateLimitEntry?
            let rateLimitsByLimitId: [String: RateLimitEntry]?
        }

        struct RateLimitEntry: Decodable {
            let limitId: String?
            let limitName: String?
            let primary: WindowPayload?
            let secondary: WindowPayload?
            let credits: CreditsPayload?
            let planType: String?
        }

        struct WindowPayload: Decodable {
            let usedPercent: Double?
            let windowDurationMins: Int?
            let resetsAt: Double?
        }

        struct CreditsPayload: Decodable {
            let hasCredits: Bool?
            let unlimited: Bool?
            let balance: FlexibleDouble?
        }
    }

    private struct FlexibleDouble: Decodable {
        let value: Double?
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let d = try? container.decode(Double.self) {
                self.value = d
            } else if let s = try? container.decode(String.self), let d = Double(s) {
                self.value = d
            } else {
                self.value = nil
            }
        }
    }

    static func fetch(timeoutSeconds: TimeInterval = 18) async -> CodexSnapshot {
        let now = Date()
        let emptyFive = QuotaWindow(label: "5h", remainingPercent: nil, resetDate: nil, statusNote: "—")
        let emptyWeek = QuotaWindow(label: "1w", remainingPercent: nil, resetDate: nil, statusNote: "—")

        guard let codexPath = CLIResolver.findBinary(
            named: "codex",
            extraCandidates: [
                "\(CLIResolver.homeDir)/.local/bin/codex",
                "\(CLIResolver.homeDir)/Applications/CodexDirect.app/Contents/Resources/codex",
                "/Applications/CodexDirect.app/Contents/Resources/codex",
                "/Applications/Codex.app/Contents/Resources/codex"
            ]
        ) else {
            return CodexSnapshot(
                planType: nil,
                fiveHour: emptyFive,
                weekly: emptyWeek,
                creditsBalance: nil,
                hasCredits: false,
                unlimitedCredits: false,
                fetchedAt: now,
                errorMessage: FetchError.binaryNotFound("codex").localizedDescription
            )
        }

        do {
            let rpcLine = try await queryRateLimits(codexPath: codexPath, timeoutSeconds: timeoutSeconds)
            return try parseResponse(rpcLine)
        } catch {
            return CodexSnapshot(
                planType: nil,
                fiveHour: emptyFive,
                weekly: emptyWeek,
                creditsBalance: nil,
                hasCredits: false,
                unlimitedCredits: false,
                fetchedAt: Date(),
                errorMessage: error.localizedDescription
            )
        }
    }

    private static func queryRateLimits(codexPath: String, timeoutSeconds: TimeInterval) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: codexPath)
                process.arguments = ["app-server"]
                process.environment = CLIResolver.defaultEnvironment

                let stdinPipe = Pipe()
                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardInput = stdinPipe
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe

                let lock = NSLock()
                var finished = false
                let finishOnce: (Result<String, Error>) -> Void = { result in
                    lock.lock()
                    defer { lock.unlock() }
                    guard !finished else { return }
                    finished = true
                    if process.isRunning {
                        process.terminate()
                    }
                    continuation.resume(with: result)
                }

                // Drain stderr in background so buffer never fills
                DispatchQueue.global(qos: .utility).async {
                    _ = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                }

                do {
                    try process.run()
                } catch {
                    finishOnce(.failure(FetchError.processFailed("启动 codex 失败: \(error.localizedDescription)")))
                    return
                }

                let timeoutWork = DispatchWorkItem {
                    finishOnce(.failure(FetchError.timeout("Codex")))
                }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeoutSeconds, execute: timeoutWork)

                let requests = [
                    #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"QuotaWidget","version":"1.0"},"capabilities":{}}}"#,
                    #"{"jsonrpc":"2.0","method":"initialized","params":{}}"#,
                    #"{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read","params":{}}"#
                ].joined(separator: "\n") + "\n"

                if let reqData = requests.data(using: .utf8) {
                    stdinPipe.fileHandleForWriting.write(reqData)
                }

                let handle = stdoutPipe.fileHandleForReading
                var buffer = Data()

                while true {
                    let chunk = handle.availableData
                    if chunk.isEmpty {
                        break
                    }
                    buffer.append(chunk)
                    while let nlRange = buffer.range(of: Data([0x0A])) {
                        let lineData = buffer.subdata(in: buffer.startIndex..<nlRange.lowerBound)
                        buffer.removeSubrange(buffer.startIndex...nlRange.lowerBound)
                        guard !lineData.isEmpty,
                              let lineStr = String(data: lineData, encoding: .utf8) else {
                            continue
                        }
                        if let obj = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any],
                           let idVal = obj["id"] as? Int, idVal == 2 {
                            timeoutWork.cancel()
                            try? stdinPipe.fileHandleForWriting.close()
                            finishOnce(.success(lineStr))
                            return
                        }
                    }
                }

                timeoutWork.cancel()
                finishOnce(.failure(FetchError.invalidOutput("Codex 未返回额度响应")))
            }
        }
    }

    private static func parseResponse(_ jsonLine: String) throws -> CodexSnapshot {
        guard let data = jsonLine.data(using: .utf8) else {
            throw FetchError.invalidOutput("编码无效")
        }
        let decoded = try JSONDecoder().decode(RpcResponse.self, from: data)
        if let errMsg = decoded.error?.message {
            throw FetchError.processFailed(errMsg)
        }
        guard let result = decoded.result else {
            throw FetchError.invalidOutput("响应缺少 result 字段")
        }
        let entry = result.rateLimits
            ?? result.rateLimitsByLimitId?["codex"]
            ?? result.rateLimitsByLimitId?.values.first

        guard let limit = entry else {
            throw FetchError.invalidOutput("未找到 Codex 限额信息")
        }

        let windows = [limit.primary, limit.secondary].compactMap { $0 }

        var fiveWindowPayload: RpcResponse.WindowPayload?
        var weekWindowPayload: RpcResponse.WindowPayload?

        for w in windows {
            let mins = w.windowDurationMins ?? 0
            if mins > 0 && mins <= 600 {
                fiveWindowPayload = w
            } else if mins > 600 {
                weekWindowPayload = w
            } else if fiveWindowPayload == nil {
                fiveWindowPayload = w
            } else if weekWindowPayload == nil {
                weekWindowPayload = w
            }
        }

        let fiveHour: QuotaWindow
        if let w = fiveWindowPayload, let used = w.usedPercent {
            let rem = min(max(100.0 - used, 0.0), 100.0)
            let reset = w.resetsAt.flatMap { $0 > 86400 ? Date(timeIntervalSince1970: $0) : nil }
            let dur = w.windowDurationMins.map { TimeInterval($0) * 60.0 } ?? (5 * 3600)
            fiveHour = QuotaWindow(label: "5h", remainingPercent: rem, resetDate: reset, statusNote: nil, windowDurationSeconds: dur)
        } else {
            fiveHour = QuotaWindow(label: "5h", remainingPercent: nil, resetDate: nil, statusNote: "未限制", windowDurationSeconds: 5 * 3600)
        }

        let weekly: QuotaWindow
        if let w = weekWindowPayload, let used = w.usedPercent {
            let rem = min(max(100.0 - used, 0.0), 100.0)
            let reset = w.resetsAt.flatMap { $0 > 86400 ? Date(timeIntervalSince1970: $0) : nil }
            let dur = w.windowDurationMins.map { TimeInterval($0) * 60.0 } ?? (7 * 86_400)
            weekly = QuotaWindow(label: "1w", remainingPercent: rem, resetDate: reset, statusNote: nil, windowDurationSeconds: dur)
        } else {
            weekly = QuotaWindow(label: "1w", remainingPercent: nil, resetDate: nil, statusNote: "未限制", windowDurationSeconds: 7 * 86_400)
        }

        return CodexSnapshot(
            planType: limit.planType,
            fiveHour: fiveHour,
            weekly: weekly,
            creditsBalance: limit.credits?.balance?.value,
            hasCredits: limit.credits?.hasCredits ?? false,
            unlimitedCredits: limit.credits?.unlimited ?? false,
            fetchedAt: Date(),
            errorMessage: nil
        )
    }
}

// MARK: - Ark Connector / ByteCloud Agent Plan Fetcher (`byted-arkcli`)

struct ArkFetcher {
    private struct SeatInfoResponse: Decodable {
        let seat_id: String?
        let control_plane: String?
        let extra_pack_type: String?
        let ok: Bool?
        let error: ApiError?

        struct ApiError: Decodable {
            let message: String?
        }
    }

    private struct UsagePlanResponse: Decodable {
        let plan: String?
        let edition: String?
        let seat_id: String?
        let currency: String?
        let windows: [WindowEntry]?
        let booster: BoosterEntry?
        let ok: Bool?
        let error: SeatInfoResponse.ApiError?

        struct WindowEntry: Decodable {
            let level: String?
            let quota_amount: FlexibleDouble?
            let used_amount: FlexibleDouble?
            let remaining_amount: FlexibleDouble?
            let subscribe_time: Double?
            let reset_time: Double?
            let duration_seconds: Double?
        }

        struct BoosterEntry: Decodable {
            let currency: String?
            let total_amount: FlexibleDouble?
            let used_amount: FlexibleDouble?
            let remaining_amount: FlexibleDouble?
            let package_count: Int?
        }
    }

    private struct FlexibleDouble: Decodable {
        let value: Double?
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let d = try? container.decode(Double.self) {
                self.value = d
            } else if let s = try? container.decode(String.self), let d = Double(s) {
                self.value = d
            } else {
                self.value = nil
            }
        }
    }

    static func isInstalled() -> Bool {
        findBinary() != nil
    }

    private static func findBinary() -> String? {
        CLIResolver.findBinary(
            named: "byted-arkcli",
            extraCandidates: [
                "\(CLIResolver.homeDir)/.local/bin/byted-arkcli",
                "\(CLIResolver.homeDir)/.local/share/byted-arkcli/bin/byted-arkcli",
                "/opt/homebrew/bin/byted-arkcli",
                "/usr/local/bin/byted-arkcli"
            ]
        )
    }

    /// Returns nil when `byted-arkcli` is not installed on this machine (so external users never see an Ark error).
    static func fetch(timeoutSeconds: TimeInterval = 18) async -> ArkSnapshot? {
        guard let arkPath = findBinary() else {
            return nil
        }

        let emptyShort = QuotaWindow(label: "5h", remainingPercent: nil, resetDate: nil, statusNote: "未限制", windowDurationSeconds: 5 * 3600)
        let emptyMain = QuotaWindow(label: "1m", remainingPercent: nil, resetDate: nil, statusNote: "—", windowDurationSeconds: 30 * 86_400)

        do {
            // Step 1: Discover active seat_id & control_plane (cn / i18n-bd)
            let seatRaw = try await runProcess(
                executablePath: arkPath,
                arguments: ["plans", "get-seat-info", "--format", "json"],
                timeoutSeconds: timeoutSeconds,
                label: "Ark Seat"
            )
            let seat = try decodeJSON(SeatInfoResponse.self, from: seatRaw)
            guard let seatId = seat.seat_id, !seatId.isEmpty else {
                let msg = seat.error?.message ?? "未找到 Ark Agent Plan 席位"
                return ArkSnapshot(
                    plan: nil,
                    edition: nil,
                    currency: "USD",
                    quotaAmount: nil,
                    usedAmount: nil,
                    remainingAmount: nil,
                    boosterRemaining: nil,
                    shortWindow: emptyShort,
                    mainWindow: emptyMain,
                    fetchedAt: Date(),
                    errorMessage: msg
                )
            }
            let site = (seat.control_plane?.isEmpty == false) ? seat.control_plane! : "cn"

            // Step 2: Query live Agent Plan usage & USD windows
            let usageRaw = try await runProcess(
                executablePath: arkPath,
                arguments: ["usage", "plan", "--seat-id", seatId, "--site", site, "--format", "json"],
                timeoutSeconds: timeoutSeconds,
                label: "Ark Plan"
            )
            let usage = try decodeJSON(UsagePlanResponse.self, from: usageRaw)
            if usage.ok == false, let errMsg = usage.error?.message {
                throw FetchError.processFailed(errMsg)
            }

            return mapUsage(usage)
        } catch {
            return ArkSnapshot(
                plan: nil,
                edition: nil,
                currency: "USD",
                quotaAmount: nil,
                usedAmount: nil,
                remainingAmount: nil,
                boosterRemaining: nil,
                shortWindow: emptyShort,
                mainWindow: emptyMain,
                fetchedAt: Date(),
                errorMessage: error.localizedDescription
            )
        }
    }

    private static func mapUsage(_ usage: UsagePlanResponse) -> ArkSnapshot {
        let windows = usage.windows ?? []

        // Prefer explicit short-term window if present (<= 1 day), and monthly / longest window as mainWindow
        let shortEntry = windows.first { w in
            let lvl = (w.level ?? "").lowercased()
            let dur = w.duration_seconds ?? 0
            return lvl.contains("5h") || lvl.contains("hour") || (dur > 0 && dur <= 24 * 3600)
        }

        let mainEntry = windows.first { ($0.level ?? "").lowercased() == "monthly" }
            ?? windows.first { ($0.level ?? "").lowercased() == "weekly" }
            ?? windows.first { ($0.level ?? "").lowercased() == "subscribe_window" }
            ?? windows.first

        let shortWindow: QuotaWindow
        if let s = shortEntry {
            shortWindow = makeWindow(defaultLabel: "5h", entry: s)
        } else {
            shortWindow = QuotaWindow(label: "5h", remainingPercent: nil, resetDate: nil, statusNote: "未限制", windowDurationSeconds: 5 * 3600)
        }

        let mainWindow: QuotaWindow
        if let m = mainEntry {
            let lbl = labelForLevel(m.level, duration: m.duration_seconds)
            mainWindow = makeWindow(defaultLabel: lbl, entry: m)
        } else {
            mainWindow = QuotaWindow(label: "1m", remainingPercent: nil, resetDate: nil, statusNote: "—", windowDurationSeconds: 30 * 86_400)
        }

        return ArkSnapshot(
            plan: usage.plan,
            edition: usage.edition,
            currency: usage.currency ?? "USD",
            quotaAmount: mainEntry?.quota_amount?.value,
            usedAmount: mainEntry?.used_amount?.value,
            remainingAmount: mainEntry?.remaining_amount?.value,
            boosterRemaining: usage.booster?.remaining_amount?.value,
            shortWindow: shortWindow,
            mainWindow: mainWindow,
            fetchedAt: Date(),
            errorMessage: nil
        )
    }

    private static func labelForLevel(_ level: String?, duration: Double?) -> String {
        let lower = (level ?? "").lowercased()
        if lower.contains("week") { return "1w" }
        if lower.contains("month") { return "1m" }
        if let dur = duration {
            if dur <= 6 * 3600 { return "5h" }
            if dur <= 8 * 86_400 { return "1w" }
        }
        return "1m"
    }

    private static func makeWindow(defaultLabel: String, entry: UsagePlanResponse.WindowEntry) -> QuotaWindow {
        let quota = entry.quota_amount?.value ?? 0
        let remaining = entry.remaining_amount?.value
        let used = entry.used_amount?.value ?? 0

        let pct: Double?
        if quota > 0 {
            let remVal = remaining ?? max(0, quota - used)
            pct = min(max((remVal / quota) * 100.0, 0.0), 100.0)
        } else {
            pct = nil
        }

        let resetDate: Date?
        if let rt = entry.reset_time, rt > 86400 {
            // Ark returns reset_time in milliseconds (e.g. 1798732800000); handle seconds defensively too
            let sec = rt > 1e11 ? (rt / 1000.0) : rt
            resetDate = Date(timeIntervalSince1970: sec)
        } else {
            resetDate = nil
        }

        let dur: TimeInterval
        if let d = entry.duration_seconds, d > 0 {
            dur = d
        } else if let st = entry.subscribe_time, let rt = entry.reset_time, rt > st {
            let diff = rt - st
            dur = diff > 1e8 ? (diff / 1000.0) : diff
        } else {
            dur = defaultLabel == "5h" ? 5 * 3600 : (defaultLabel == "1w" ? 7 * 86_400 : 30 * 86_400)
        }

        return QuotaWindow(
            label: defaultLabel,
            remainingPercent: pct,
            resetDate: resetDate,
            statusNote: nil,
            windowDurationSeconds: dur
        )
    }

    private static func decodeJSON<T: Decodable>(_ type: T.Type, from raw: String) throws -> T {
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}") else {
            throw FetchError.invalidOutput("未返回有效 JSON")
        }
        let slice = String(raw[start...end])
        guard let data = slice.data(using: .utf8) else {
            throw FetchError.invalidOutput("编码无效")
        }
        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func runProcess(
        executablePath: String,
        arguments: [String],
        timeoutSeconds: TimeInterval,
        label: String
    ) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executablePath)
                process.arguments = arguments
                process.environment = CLIResolver.defaultEnvironment

                let stdoutPipe = Pipe()
                let stderrPipe = Pipe()
                process.standardOutput = stdoutPipe
                process.standardError = stderrPipe
                process.standardInput = FileHandle.nullDevice

                let lock = NSLock()
                var finished = false
                var stdoutData = Data()
                var stderrData = Data()

                let finishOnce: (Result<String, Error>) -> Void = { result in
                    lock.lock()
                    defer { lock.unlock() }
                    guard !finished else { return }
                    finished = true
                    continuation.resume(with: result)
                }

                let group = DispatchGroup()
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stdoutData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }
                group.enter()
                DispatchQueue.global(qos: .utility).async {
                    stderrData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                    group.leave()
                }

                do {
                    try process.run()
                } catch {
                    finishOnce(.failure(FetchError.processFailed("启动 \(label) 失败: \(error.localizedDescription)")))
                    return
                }

                let timeoutWork = DispatchWorkItem {
                    if process.isRunning {
                        process.terminate()
                    }
                    finishOnce(.failure(FetchError.timeout(label)))
                }
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeoutSeconds, execute: timeoutWork)

                process.waitUntilExit()
                timeoutWork.cancel()
                group.wait()

                let outStr = String(data: stdoutData, encoding: .utf8) ?? ""
                let errStr = String(data: stderrData, encoding: .utf8) ?? ""

                if !outStr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    finishOnce(.success(outStr))
                } else {
                    let detail = errStr.split(separator: "\n").last.map(String.init) ?? "退出码 \(process.terminationStatus)"
                    finishOnce(.failure(FetchError.processFailed(detail)))
                }
            }
        }
    }
}
