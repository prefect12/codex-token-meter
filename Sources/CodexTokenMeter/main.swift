import Cocoa
import Foundation
import ServiceManagement
import UserNotifications

// MARK: - Command Line Entrypoints

if CommandLine.arguments.contains("--print-us-relay") {
    let hours = USRelayHours.current()
    let quota = ClaudeStatuslineStore().read()
    let report = ClaudeTokenScanner(rootURLs: [USRelayHours.usageURL]).scan(window: .week)
    let payload: [String: Any] = [
        "enabled": USRelayHours.isConfigured,
        "source": "US VPS Claude Code",
        "timezone": "America/New_York",
        "window": "Mon-Fri 09:00-18:00",
        "allowed": hours?.allowed ?? false,
        "in_working_hours": hours?.inWorkingHours ?? false,
        "outside_hours_mode": "warn",
        "status_bar_metrics": AppSettings.statusBarMetrics.map(\.rawValue),
        "state": hours?.state.rawValue ?? "not_configured",
        "clock": hours?.clock ?? "",
        "menu_clock": hours?.menuClock ?? "",
        "remote_week_tokens": report.usage.total,
        "remote_week_events": report.events,
        "five_hour_used_percent": quota?.fiveHour?.usedPercent as Any? ?? NSNull(),
        "seven_day_used_percent": quota?.sevenDay?.usedPercent as Any? ?? NSNull(),
        "quota_is_stale": quota?.isStale as Any? ?? NSNull()
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) { print(text) }
    exit(0)
}

if CommandLine.arguments.contains("--use-claude-menu-quota") {
    // Replace the requested Aiberm slot while retaining an existing Codex metric.
    if AppSettings.statusBarPrimaryMetric == .aibermBalance {
        AppSettings.statusBarPrimaryMetric = .claudeFiveHour
    }
    if AppSettings.statusBarSecondaryMetric == .aibermBalance || !AppSettings.statusBarMetrics.contains(.claudeFiveHour) {
        AppSettings.statusBarSecondaryMetric = .claudeFiveHour
    }
    if AppSettings.statusBarPrimaryMetric == .claudeFiveHour && AppSettings.statusBarSecondaryMetric == .claudeFiveHour {
        AppSettings.statusBarSecondaryMetric = nil
    }
    print("Menu bar metrics: " + AppSettings.statusBarMetrics.map(\.rawValue).joined(separator: ", "))
    exit(0)
}

if CommandLine.arguments.contains("--use-aiberm-menu-balance") {
    let claudeMetrics: Set<StatusBarMetric> = [.claudeFiveHour, .claudeWeekly, .fableWeekly]
    if claudeMetrics.contains(AppSettings.statusBarPrimaryMetric) { AppSettings.statusBarPrimaryMetric = .aibermBalance }
    if let secondary = AppSettings.statusBarSecondaryMetric, claudeMetrics.contains(secondary) { AppSettings.statusBarSecondaryMetric = .aibermBalance }
    if !AppSettings.statusBarMetrics.contains(.aibermBalance) { AppSettings.statusBarSecondaryMetric = .aibermBalance }
    if AppSettings.statusBarPrimaryMetric == .aibermBalance && AppSettings.statusBarSecondaryMetric == .aibermBalance { AppSettings.statusBarSecondaryMetric = nil }
    print("Menu bar metrics: " + AppSettings.statusBarMetrics.map(\.rawValue).joined(separator: ", "))
    exit(0)
}

// Read-only provider diagnostics. No model inference calls and no credentials in output.
if CommandLine.arguments.contains("--refresh-aiberm-billing") {
    var cache = AibermBillingCache()
    var errors: [String: String] = [:]
    for (scope, credential) in [("key", AibermCredential.discover()), ("account", AibermAccountKeychain.read())] {
        guard let credential else { errors[scope] = "not_configured"; continue }
        do {
            let snapshot = try AibermBillingClient().fetch(credential)
            if scope == "key" { cache.key = snapshot } else { cache.account = snapshot }
        } catch { errors[scope] = (error as? AibermBillingError)?.rawValue ?? "network" }
    }
    // Preserve a last successful reading on transient failure, but bind it to the current credential.
    if let data = try? Data(contentsOf: AibermBillingStore.cacheURL),
       let old = try? JSONDecoder().decode(AibermBillingCache.self, from: data) {
        let matched = old.matching(key: AibermCredential.discover(), account: AibermAccountKeychain.read())
        if cache.key == nil { cache.key = matched.key }
        if cache.account == nil { cache.account = matched.account }
    }
    try? AibermBillingStore.persist(cache)
    let payload: [String: Any] = ["key_spent_usd": cache.key?.spentUSD as Any? ?? NSNull(),
        "key_unlimited": cache.key?.unlimited as Any? ?? NSNull(),
        "account_balance_usd": cache.account?.remainingUSD as Any? ?? NSNull(), "errors": errors]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) { print(text) }
    exit(errors["key"] == nil || errors["account"] == nil ? 0 : 1)
}

if let argument = CommandLine.arguments.first(where: { $0.hasPrefix("--export-machine-report=") }) {
    let rawPath = String(argument.dropFirst("--export-machine-report=".count))
    guard !rawPath.isEmpty else {
        fputs("--export-machine-report requires a directory path\n", stderr)
        exit(2)
    }
    let scanner = CodexTokenScanner(rootURLs: AppSettings.logFolderURLs)
    let localCodex = scanner.scan(days: 365)
    let accountUsage = AppSettings.profileAPITotalsEnabled ? AccountUsageReader().read() : nil
    MachineUsageReportStore.shared.record(
        localCodexReport: localCodex,
        accountUsage: accountUsage,
        liveLimits: LiveRateLimitCacheStore.read()
    )
    do {
        let requestedURL = URL(fileURLWithPath: (rawPath as NSString).expandingTildeInPath)
        let output = try MachineUsageReportStore.shared.exportArchive(
            to: requestedURL.pathExtension.lowercased() == "zip"
                ? requestedURL
                : requestedURL.appendingPathComponent("AI-Token-Meter-Usage-Report.zip")
        )
        print(output.path)
    } catch {
        fputs("Failed to export machine usage report: \(error)\n", stderr)
        exit(1)
    }
    exit(0)
}

if CommandLine.arguments.contains("--claude-statusline") {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    do {
        let store = ClaudeStatuslineStore()
        let snapshot = try store.capture(stdinData: data)
        print(store.statuslineText(from: data, snapshot: snapshot))
    } catch {
        fputs("Failed to capture Claude statusline: \(error)\n", stderr)
        print("AI Token Meter")
    }
    exit(0)
}

if CommandLine.arguments.contains("--gemini-statusline") {
    let data = FileHandle.standardInput.readDataToEndOfFile()
    do {
        let store = GeminiStatuslineStore()
        let snapshot = try store.capture(stdinData: data)
        print(store.statuslineText(snapshot: snapshot))
    } catch {
        fputs("Failed to capture Gemini statusline: \(error)\n", stderr)
        print("AI Token Meter")
    }
    exit(0)
}

if CommandLine.arguments.contains("--print-version") {
    let info = Bundle.main.infoDictionary ?? [:]
    let bundleURL = Bundle.main.bundleURL
    let executablePath = Bundle.main.executableURL?.path ?? CommandLine.arguments.first ?? ""
    let payload: [String: Any] = [
        "bundle_display_name": info["CFBundleDisplayName"] as? String ?? "",
        "bundle_name": info["CFBundleName"] as? String ?? "",
        "bundle_identifier": info["CFBundleIdentifier"] as? String ?? "",
        "version": info["CFBundleShortVersionString"] as? String ?? "",
        "build": info["CFBundleVersion"] as? String ?? "",
        "bundle_path": bundleURL.path,
        "executable_path": executablePath,
        "is_app_bundle": bundleURL.pathExtension == "app",
        "running_from_applications": bundleURL.path.hasPrefix("/Applications/"),
        "git_branch": info["CodexBuildGitBranch"] as? String ?? "",
        "git_commit": info["CodexBuildGitCommit"] as? String ?? "",
        "git_describe": info["CodexBuildGitDescribe"] as? String ?? "",
        "build_timestamp": info["CodexBuildTimestamp"] as? String ?? ""
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(0)
}

if CommandLine.arguments.contains("--print-profile") {
    let snapshot = AccountUsageReader().read()
    let payload: [String: Any] = [
        "profile_api_totals_enabled": AppSettings.profileAPITotalsEnabled,
        "present": snapshot != nil,
        "has_data": snapshot?.hasData ?? false,
        "lifetime_tokens": snapshot?.summary.lifetimeTokens ?? 0,
        "peak_daily_tokens": snapshot?.summary.peakDailyTokens ?? 0,
        "longest_running_turn_sec": snapshot?.summary.longestRunningTurnSec ?? 0,
        "current_streak_days": snapshot?.summary.currentStreakDays ?? 0,
        "longest_streak_days": snapshot?.summary.longestStreakDays ?? 0,
        "daily_bucket_count": snapshot?.dailyUsageBuckets.count ?? 0,
        "profile_day_total": snapshot?.report(window: .day).usage.total ?? 0,
        "profile_week_total": snapshot?.report(window: .week).usage.total ?? 0,
        "profile_month_total": snapshot?.report(window: .month).usage.total ?? 0,
        "last_daily_bucket": snapshot?.dailyUsageBuckets.last.map { ["start_date": $0.startDate, "tokens": $0.tokens] } ?? [:]
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(0)
}

if CommandLine.arguments.contains("--grant-claude-keychain") {
    let refresher = ClaudeOAuthUsageRefresher.shared
    let granted = refresher.needsInitialKeychainAccess ? refresher.requestInitialKeychainAccess() : true
    AppSettings.claudeKeychainAccessRequested = true
    AppSettings.claudeKeychainAccessEnabled = granted
    let claudeStore = ClaudeStatuslineStore()
    let refreshed = granted ? refresher.refreshIfNeeded(store: claudeStore) : false
    let snapshot = claudeStore.read()
    let payload: [String: Any] = [
        "granted": granted,
        "refreshed": refreshed,
        "outcome": refresher.lastOutcome,
        "captured_at": snapshot?.capturedAt?.description ?? "",
        "is_stale": snapshot?.isStale ?? true,
        "five_hour_used_percent": snapshot?.fiveHour?.usedPercent ?? -1,
        "seven_day_used_percent": snapshot?.sevenDay?.usedPercent ?? -1,
        "fable_seven_day_used_percent": snapshot?.fableSevenDay?.usedPercent ?? -1
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(granted ? 0 : 1)
}

if CommandLine.arguments.contains("--refresh-claude-usage") {
    let claudeStore = ClaudeStatuslineStore()
    let refreshed = ClaudeOAuthUsageRefresher.shared.refreshIfNeeded(store: claudeStore)
    let snapshot = claudeStore.read()
    let payload: [String: Any] = [
        "refreshed": refreshed,
        "outcome": ClaudeOAuthUsageRefresher.shared.lastOutcome,
        "keychain_access_enabled": AppSettings.claudeKeychainAccessEnabled,
        "captured_at": snapshot?.capturedAt?.description ?? "",
        "is_stale": snapshot?.isStale ?? true,
        "five_hour_used_percent": snapshot?.fiveHour?.usedPercent ?? -1,
        "seven_day_used_percent": snapshot?.sevenDay?.usedPercent ?? -1,
        "fable_seven_day_used_percent": snapshot?.fableSevenDay?.usedPercent ?? -1
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(0)
}

if CommandLine.arguments.contains("--print-live") {
    let claudeStore = ClaudeStatuslineStore()
    let limits = combinedLiveLimits(claudeStore: claudeStore)
    let codexLimits = codexTrackedLiveLimits(limits)
    AppSettings.learnModelLimit(from: codexLimits)
    CostHistoryStore.shared.record(limits: codexLimits)
    QuotaCycleStore.shared.record(limits: limits)
    LiveRateLimitCacheStore.write(limits)
    let payload = limits.map { limit in
        [
            "id": limit.id,
            "name": limit.name,
            "plan_type": limit.planType ?? "",
            "primary_percent": limit.primary?.usedPercent ?? -1,
            "primary_remaining_percent": limit.primary?.remainingPercent ?? -1,
            "weekly_percent": limit.secondary?.usedPercent ?? -1,
            "weekly_remaining_percent": limit.secondary?.remainingPercent ?? -1,
            "primary_resets_at": limit.primary?.resetsAt?.description ?? "",
            "weekly_resets_at": limit.secondary?.resetsAt?.description ?? ""
        ] as [String: Any]
    }
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(0)
}

if CommandLine.arguments.contains("--print-service-status") {
    let snapshot = CodexServiceStatusReader().read()
    let payload: [String: Any] = [
        "present": snapshot != nil,
        "updated_at": snapshot?.statusPageUpdatedAt?.description ?? "",
        "read_at": snapshot?.readAt.description ?? "",
        "overall_status": snapshot?.overallStatus ?? "",
        "degraded_component_count": snapshot?.degradedComponents.count ?? 0,
        "component_count": snapshot?.components.count ?? 0,
        "components": snapshot?.components.map { ["name": $0.name, "status": $0.status] } ?? [],
        "active_incident": snapshot?.activeIncident.map { incident in
            [
                "name": incident.name,
                "status": incident.status,
                "message": incident.message,
                "created_at": incident.createdAt?.description ?? "",
                "updated_at": incident.updatedAt?.description ?? ""
            ] as [String: Any]
        } ?? [:]
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(0)
}

if CommandLine.arguments.contains("--refresh-openrouter-pricing") {
    let semaphore = DispatchSemaphore(value: 0)
    var refreshed = false
    OpenRouterPricingCatalog.shared.refreshIfNeeded(force: true) { succeeded in
        refreshed = succeeded
        semaphore.signal()
    }
    let completed = semaphore.wait(timeout: .now() + 35) == .success
    let status = OpenRouterPricingCatalog.shared.status()
    let payload: [String: Any] = [
        "completed": completed,
        "refreshed": refreshed,
        "model_count": status.modelCount,
        "fetched_at": status.fetchedAt?.description ?? "",
        "cache_path": AppSettings.openRouterPricingCatalogCacheURL.path
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(completed && status.modelCount > 0 ? 0 : 1)
}

if CommandLine.arguments.contains("--print") {
    let scanner = CodexTokenScanner(rootURLs: AppSettings.logFolderURLs)
    let geminiScanner = GeminiTokenScanner(rootURLs: AppSettings.geminiLogFolderURLs)
    let claudeScanner = ClaudeTokenScanner(rootURLs: AppSettings.claudeLogFolderURLs)
    let requestedWindow = requestedWindow(from: CommandLine.arguments)
    let hours = requestedHours(from: CommandLine.arguments)
    let quota = requestedQuota(from: CommandLine.arguments) ?? .all
    let report = requestedWindow.map { scanReport(window: $0, source: quota, codexScanner: scanner, geminiScanner: geminiScanner, claudeScanner: claudeScanner) }
        ?? scanReport(hours: hours, source: quota, codexScanner: scanner, geminiScanner: geminiScanner, claudeScanner: claudeScanner)
    let externalAPI = ExternalAPICostStore.read()
    let apiEstimate = APICostEstimator.estimate(report: report)
    let externalAPIPayload: [String: Any] = [
        "configured_path": AppSettings.externalAPICostURL.path,
        "present": externalAPI != nil,
        "has_data": externalAPI?.hasData ?? false,
        "usd_value": externalAPI?.usdValue ?? 0,
        "total_tokens": externalAPI?.totalTokens ?? 0,
        "updated_at": externalAPI?.updatedAt ?? ""
    ]
    let payload: [String: Any] = [
        "hours": requestedWindow?.rawValue ?? hours,
        "window": requestedWindow?.shortTitle ?? "rolling",
        "quota": quota.rawValue,
        "model_limit_id": AppSettings.modelLimitID,
        "model_limit_name": AppSettings.modelLimitName,
        "log_roots": scanner.rootPaths + geminiScanner.rootPaths + claudeScanner.rootPaths,
        "sessions": report.sessions,
        "events": report.events,
        "turns": report.turns,
        "input": report.usage.input,
        "cached_input": report.usage.cachedInput,
        "cache_creation_input": report.usage.cacheCreationInput,
        "cache_creation_input_1h": report.usage.cacheCreationInput1h,
        "fresh_input": report.usage.freshInput,
        "output": report.usage.output,
        "reasoning_output": report.usage.reasoningOutput,
        "total": report.usage.total,
        "cache_percent": report.usage.cachePercent,
        "api_equivalent_usd": apiEstimate.usdValue,
        "api_equivalent_priced_tokens": apiEstimate.pricedTokens,
        "api_equivalent_total_tokens": apiEstimate.totalTokens,
        "api_equivalent_coverage_percent": apiEstimate.coveragePercent,
        "external_api_cost": externalAPIPayload,
        "hour_buckets": report.byHour.count,
        "model_breakdown": report.modelBreakdown.map { model in
            let modelAPIEstimate = APICostEstimator.estimate(usage: model.usage, modelName: model.name)
            return [
                "name": model.name,
                "turns": model.turns,
                "sessions": model.sessions,
                "events": model.events,
                "total": model.usage.total,
                "input": model.usage.input,
                "cached_input": model.usage.cachedInput,
                "cache_creation_input": model.usage.cacheCreationInput,
                "cache_creation_input_1h": model.usage.cacheCreationInput1h,
                "output": model.usage.output,
                "api_equivalent_usd": modelAPIEstimate.usdValue,
                "api_equivalent_priced_tokens": modelAPIEstimate.pricedTokens
            ] as [String: Any]
        },
        "by_day": report.byDay.map { day in
            let dayAPIEstimate = APICostEstimator.estimate(day: day)
            return [
                "day": day.day,
                "sessions": day.sessions,
                "events": day.events,
                "turns": day.turns,
                "input": day.usage.input,
                "cached_input": day.usage.cachedInput,
                "cache_creation_input": day.usage.cacheCreationInput,
                "cache_creation_input_1h": day.usage.cacheCreationInput1h,
                "fresh_input": day.usage.freshInput,
                "output": day.usage.output,
                "reasoning_output": day.usage.reasoningOutput,
                "total": day.usage.total,
                "api_equivalent_usd": dayAPIEstimate.usdValue,
                "api_equivalent_coverage_percent": dayAPIEstimate.coveragePercent,
                "model_breakdown": day.modelBreakdown.map { model in
                    let modelAPIEstimate = APICostEstimator.estimate(usage: model.usage, modelName: model.name)
                    return [
                        "name": model.name,
                        "turns": model.turns,
                        "sessions": model.sessions,
                        "events": model.events,
                        "total": model.usage.total,
                        "input": model.usage.input,
                        "cached_input": model.usage.cachedInput,
                        "cache_creation_input": model.usage.cacheCreationInput,
                        "cache_creation_input_1h": model.usage.cacheCreationInput1h,
                        "output": model.usage.output,
                        "api_equivalent_usd": modelAPIEstimate.usdValue
                    ] as [String: Any]
                }
            ] as [String: Any]
        }
    ]
    if let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
       let text = String(data: data, encoding: .utf8) {
        print(text)
    }
    exit(0)
}

if CommandLine.arguments.contains("--render-dashboard") || CommandLine.arguments.contains(where: { $0.hasPrefix("--render-dashboard=") }) {
    do {
        let url = try renderDashboardSnapshot(arguments: CommandLine.arguments)
        print(url.path)
    } catch {
        fputs("Failed to render dashboard: \(error)\n", stderr)
        exit(1)
    }
    exit(0)
}

if CommandLine.arguments.contains("--render-hourly-calendar") || CommandLine.arguments.contains(where: { $0.hasPrefix("--render-hourly-calendar=") }) {
    do {
        let url = try renderHourlyCalendarSnapshot(arguments: CommandLine.arguments)
        print(url.path)
    } catch {
        fputs("Failed to render hourly calendar: \(error)\n", stderr)
        exit(1)
    }
    exit(0)
}

if CommandLine.arguments.contains("--render-details") || CommandLine.arguments.contains(where: { $0.hasPrefix("--render-details=") }) {
    do {
        let url = try renderDetailsSnapshot(arguments: CommandLine.arguments)
        print(url.path)
    } catch {
        fputs("Failed to render details: \(error)\n", stderr)
        exit(1)
    }
    exit(0)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.run()
