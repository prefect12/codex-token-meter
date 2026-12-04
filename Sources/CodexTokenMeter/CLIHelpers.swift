import Cocoa
import Foundation
import ServiceManagement
import UserNotifications

// MARK: - CLI And Snapshot Rendering

func requestedWindow(from arguments: [String]) -> WindowOption? {
    arguments.compactMap { argument -> WindowOption? in
        guard argument.hasPrefix("--window=") else { return nil }
        switch argument.dropFirst("--window=".count) {
        case "24h", "day": return .day
        case "7d", "week": return .week
        case "30d", "month": return .month
        default: return nil
        }
    }.first
}

func requestedQuota(from arguments: [String]) -> QuotaViewOption? {
    arguments.compactMap { argument -> QuotaViewOption? in
        guard argument.hasPrefix("--quota=") else { return nil }
        return QuotaViewOption.option(from: String(argument.dropFirst("--quota=".count)))
    }.first
}

func scanReport(
    window: WindowOption,
    source: QuotaViewOption,
    codexScanner: CodexTokenScanner,
    geminiScanner: GeminiTokenScanner = GeminiTokenScanner(rootURLs: AppSettings.geminiLogFolderURLs),
    claudeScanner: ClaudeTokenScanner
) -> TokenReport {
    switch source {
    case .all:
        let enabled = Set(QuotaViewOption.visiblePlatformCases)
        var reports: [TokenReport] = []
        if enabled.contains(.codex) { reports.append(codexScanner.scan(window: window, partition: .codex)) }
        if enabled.contains(.gemini) { reports.append(geminiScanner.scan(window: window)) }
        if enabled.contains(.claude) { reports.append(claudeScanner.scan(window: window)) }
        if enabled.contains(.api) {
            reports.append(mergedTokenReport([
                codexScanner.scan(window: window, partition: .api),
                ExternalAPIUsageStore.readReport(window: window),
                OpenCodeTokenScanner.shared.scan(window: window)
            ]))
        }
        return mergedTokenReport(reports)
    case .codex:
        return codexScanner.scan(window: window, partition: .codex)
    case .gemini:
        return geminiScanner.scan(window: window)
    case .claude:
        return claudeScanner.scan(window: window)
    case .api:
        return mergedTokenReport([
            codexScanner.scan(window: window, partition: .api),
            ExternalAPIUsageStore.readReport(window: window),
            OpenCodeTokenScanner.shared.scan(window: window)
        ])
    }
}

func scanReport(
    hours: Int,
    source: QuotaViewOption,
    codexScanner: CodexTokenScanner,
    geminiScanner: GeminiTokenScanner = GeminiTokenScanner(rootURLs: AppSettings.geminiLogFolderURLs),
    claudeScanner: ClaudeTokenScanner
) -> TokenReport {
    switch source {
    case .all:
        let enabled = Set(QuotaViewOption.visiblePlatformCases)
        var reports: [TokenReport] = []
        if enabled.contains(.codex) { reports.append(codexScanner.scan(hours: hours, partition: .codex)) }
        if enabled.contains(.gemini) { reports.append(geminiScanner.scan(hours: hours)) }
        if enabled.contains(.claude) { reports.append(claudeScanner.scan(hours: hours)) }
        if enabled.contains(.api) {
            reports.append(mergedTokenReport([
                codexScanner.scan(hours: hours, partition: .api),
                ExternalAPIUsageStore.readReport(hours: hours),
                OpenCodeTokenScanner.shared.scan(hours: hours)
            ]))
        }
        return mergedTokenReport(reports)
    case .codex:
        return codexScanner.scan(hours: hours, partition: .codex)
    case .gemini:
        return geminiScanner.scan(hours: hours)
    case .claude:
        return claudeScanner.scan(hours: hours)
    case .api:
        return mergedTokenReport([
            codexScanner.scan(hours: hours, partition: .api),
            ExternalAPIUsageStore.readReport(hours: hours),
            OpenCodeTokenScanner.shared.scan(hours: hours)
        ])
    }
}

func requestedHours(from arguments: [String], defaultValue: Int = WindowOption.week.rawValue) -> Int {
    arguments.compactMap { argument -> Int? in
        guard argument.hasPrefix("--hours=") else { return nil }
        return Int(argument.dropFirst("--hours=".count))
    }.first ?? defaultValue
}

func requestedDetailsSection(from arguments: [String]) -> DetailsSection {
    let rawSection = arguments
        .compactMap { argument -> String? in
            guard argument.hasPrefix("--section=") else { return nil }
            return String(argument.dropFirst("--section=".count))
        }
        .first ?? "overview"

    switch rawSection {
    case "overview": return .overview
    case "calendar": return .calendar
    case "hours", "hourly": return .hours
    case "insights": return .insights
    case "reasoning", "reasoning-depth", "reasoning_depth": return .reasoning
    case "ranking", "combination-ranking", "combination_ranking": return .combinationRanking
    case "costs": return .costs
    case "models": return .models
    case "model-defaults", "model_defaults", "model-routing", "model_routing": return .modelRouting
    case "billing", "api-billing": return .billing
    case "storage": return .storage
    case "settings": return .settings
    case "diagnostics": return .diagnostics
    case "about": return .about
    default: return .overview
    }
}

func requestedDetailsSource(from arguments: [String]) -> QuotaViewOption? {
    arguments.compactMap { argument -> QuotaViewOption? in
        if argument.hasPrefix("--details-source=") {
            return QuotaViewOption.option(from: String(argument.dropFirst("--details-source=".count)))
        }
        if argument.hasPrefix("--source=") {
            return QuotaViewOption.option(from: String(argument.dropFirst("--source=".count)))
        }
        return nil
    }.first
}

// MARK: - Snapshot Redaction

/// Replaces personal folder names in rendered snapshots with generic demo
/// names so screenshots can be published without leaking local directories.
struct SnapshotRedactor {
    private static let demoNames = [
        "orion-app", "atlas-api", "nova-web", "pulse-service", "quartz-cli",
        "delta-docs", "ember-ml", "lumen-site", "vega-infra", "koda-tools",
        "argo-batch", "iris-mobile", "sable-sdk", "tarn-proxy", "wren-bot"
    ]

    private var assignedNames: [String: String] = [:]

    static func requested(from arguments: [String]) -> Bool {
        arguments.contains("--redact")
    }

    mutating func demoName(forFolder folder: String) -> String {
        let key = URL(fileURLWithPath: (folder as NSString).standardizingPath).lastPathComponent
        if let existing = assignedNames[key] { return existing }
        let name = assignedNames.count < Self.demoNames.count
            ? Self.demoNames[assignedNames.count]
            : "project-\(assignedNames.count + 1)"
        assignedNames[key] = name
        return name
    }

    func homeAbbreviated(_ path: String) -> String {
        let home = NSHomeDirectory()
        return path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }

    mutating func redact(_ report: RepoInsightsReport) -> RepoInsightsReport {
        var result = report
        result.rows = report.rows.map { row in
            var row = row
            let name = demoName(forFolder: row.primaryFolder.isEmpty ? row.key : row.primaryFolder)
            row.key = "~/dev/\(name)"
            row.displayName = "github/\(name)"
            row.primaryFolder = "~/dev/\(name)"
            row.folders = ["~/dev/\(name)"]
            return row
        }
        return result
    }

    mutating func redact(_ reports: [Int: RepoInsightsReport]) -> [Int: RepoInsightsReport] {
        var result = reports
        for (days, report) in reports {
            result[days] = redact(report)
        }
        return result
    }

    mutating func redact(_ snapshot: DetailsSnapshot) -> DetailsSnapshot {
        var result = snapshot
        result.repoInsights = redact(snapshot.repoInsights)
        result.repoInsightReports = redact(snapshot.repoInsightReports)
        result.codexRepoInsights = redact(snapshot.codexRepoInsights)
        result.codexRepoInsightReports = redact(snapshot.codexRepoInsightReports)
        result.geminiRepoInsights = redact(snapshot.geminiRepoInsights)
        result.geminiRepoInsightReports = redact(snapshot.geminiRepoInsightReports)
        result.claudeRepoInsights = redact(snapshot.claudeRepoInsights)
        result.claudeRepoInsightReports = redact(snapshot.claudeRepoInsightReports)
        return result
    }

    mutating func redact(_ storage: StorageSnapshot) -> StorageSnapshot {
        var result = storage
        result.projects = storage.projects.map { project in
            let name = demoName(forFolder: project.path)
            return StorageProjectUsage(
                name: name,
                path: "~/dev/\(name)",
                platform: project.platform,
                bytes: project.bytes,
                fileCount: project.fileCount,
                newestModified: project.newestModified
            )
        }
        result.categories = storage.categories.map { category in
            var category = category
            category.roots = category.roots.map(homeAbbreviated)
            return category
        }
        return result
    }
}

func writePNG(of view: NSView, to url: URL) throws {
    guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
        throw NSError(domain: "CodexTokenMeter", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to create bitmap"])
    }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "CodexTokenMeter", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode PNG"])
    }
    try data.write(to: url, options: [.atomic])
}

func renderHourlyCalendarSnapshot(arguments: [String]) throws -> URL {
    let outputURL = arguments
        .compactMap { argument -> URL? in
            guard argument.hasPrefix("--render-hourly-calendar=") else { return nil }
            return URL(fileURLWithPath: String(argument.dropFirst("--render-hourly-calendar=".count)))
        }
        .first ?? URL(fileURLWithPath: "/tmp/ai-token-meter-hourly-calendar.png")
    let formatter = DateFormatter()
    formatter.calendar = appCalendar()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = appTimeZone()
    formatter.dateFormat = "yyyy-MM-dd"
    guard let selected = formatter.date(from: "2026-09-03"),
          let earliest = formatter.date(from: "2025-09-15"),
          let latest = formatter.date(from: "2026-09-09") else {
        throw NSError(domain: "CodexTokenMeter", code: 3, userInfo: [NSLocalizedDescriptionKey: "Failed to build deterministic calendar dates"])
    }
    let calendarView = HourlyCalendarView(frame: NSRect(x: 0, y: 0, width: 304, height: 270))
    calendarView.configure(date: selected, minimumDate: earliest, maximumDate: latest)
    calendarView.layoutSubtreeIfNeeded()
    try writePNG(of: calendarView, to: outputURL)
    return outputURL
}

func renderDashboardSnapshot(arguments: [String]) throws -> URL {
    let scanner = CodexTokenScanner(rootURLs: AppSettings.logFolderURLs)
    let geminiScanner = GeminiTokenScanner(rootURLs: AppSettings.geminiLogFolderURLs)
    let claudeScanner = ClaudeTokenScanner(rootURLs: AppSettings.claudeLogFolderURLs)
    let window = requestedWindow(from: arguments) ?? .week
    let requestedQuota = requestedQuota(from: arguments) ?? QuotaViewOption.visibleDefault
    let quota = QuotaViewOption.visibleSelectorOptions.contains(requestedQuota) ? requestedQuota : QuotaViewOption.visibleDefault
    let outputURL = arguments
        .compactMap { argument -> URL? in
            guard argument.hasPrefix("--render-dashboard=") else { return nil }
            return URL(fileURLWithPath: String(argument.dropFirst("--render-dashboard=".count)))
        }
        .first ?? URL(fileURLWithPath: "/tmp/codex-token-meter-dashboard.png")
    if arguments.contains("--demo-data") {
        let view = DashboardView(frame: NSRect(origin: .zero, size: DashboardView.idealSize))
        view.update(DemoSnapshotFactory.dashboardState(window: window, quota: quota))
        let preferredSize = view.preferredPopoverSize
        view.frame = NSRect(origin: .zero, size: preferredSize)
        view.layoutSubtreeIfNeeded()
        try writePNG(of: view, to: outputURL)
        return outputURL
    }
    let enabled = Set(QuotaViewOption.visiblePlatformCases)
    let codexReport = quota == .all && enabled.contains(.codex) ? scanner.scan(window: window, partition: .codex) : nil
    let geminiReport = quota == .all && enabled.contains(.gemini) ? geminiScanner.scan(window: window) : nil
    let claudeReport = quota == .all && enabled.contains(.claude) ? claudeScanner.scan(window: window) : nil
    let apiReport = quota == .all && enabled.contains(.api)
        ? mergedTokenReport([
            scanner.scan(window: window, partition: .api),
            ExternalAPIUsageStore.readReport(window: window),
            OpenCodeTokenScanner.shared.scan(window: window)
        ])
        : nil
    let report = quota == .all
        ? mergedTokenReport([codexReport, geminiReport, claudeReport, apiReport].compactMap { $0 })
        : scanReport(window: window, source: quota, codexScanner: scanner, geminiScanner: geminiScanner, claudeScanner: claudeScanner)
    let liveLimits = combinedLiveLimits()
    let resetCredits = RateLimitResetCreditsReader().read(timeout: 8)
    let serviceStatus = CodexServiceStatusReader().read()
    let claudeServiceStatus = CodexServiceStatusReader.claude().read()
    let accountUsage = AppSettings.profileAPITotalsEnabled ? AccountUsageReader().read() : nil
    let profileReport = AppSettings.profileAPITotalsEnabled
        ? profileBackedReport(
            window: window,
            quota: quota,
            accountUsage: accountUsage,
            localReport: report,
            localCodexReport: codexReport,
            localGeminiReport: geminiReport,
            localClaudeReport: claudeReport,
            localAPIReport: apiReport
        )
        : nil

    let state = DashboardState(
        report: report,
        codexReport: codexReport,
        geminiReport: geminiReport,
        claudeReport: claudeReport,
        apiReport: apiReport,
        profileReport: profileReport,
        accountUsage: accountUsage,
        costReferenceReport: nil,
        liveLimits: liveLimits,
        resetCredits: resetCredits,
        serviceStatus: serviceStatus,
        claudeServiceStatus: claudeServiceStatus,
        selectedWindow: window,
        selectedQuota: quota,
        nextRefreshAt: Date().addingTimeInterval(300),
        isLoading: false,
        error: nil
    )
    let view = DashboardView(frame: NSRect(origin: .zero, size: DashboardView.idealSize))
    view.update(state)
    let preferredSize = view.preferredPopoverSize
    view.frame = NSRect(origin: .zero, size: preferredSize)
    view.layoutSubtreeIfNeeded()
    try writePNG(of: view, to: outputURL)
    return outputURL
}

func renderDetailsSnapshot(arguments: [String]) throws -> URL {
    if requestedDetailsSection(from: arguments) == .billing {
        let outputPath = arguments.first { $0.hasPrefix("--render-details=") }.map { String($0.dropFirst("--render-details=".count)) } ?? "/tmp/aiberm-billing.png"
        let width = arguments.first { $0.hasPrefix("--render-width=") }.flatMap { Double($0.dropFirst("--render-width=".count)) } ?? 1280
        let view = UsageDetailsView(frame: NSRect(x: 0, y: 0, width: width, height: 760))
        view.usesDemoData = arguments.contains("--demo-data")
        if view.usesDemoData {
            let date = Date()
            view.billingView.demoCache = AibermBillingCache(
                key: AibermBillingSnapshot(fingerprint: "demo", fetchedAt: date, host: "aiberm.com", spentUSD: 0.018832, remainingUSD: nil, unlimited: true, requestCount: nil, expiresAt: nil),
                account: AibermBillingSnapshot(fingerprint: "demo-account", fetchedAt: date, host: "aiberm.com", spentUSD: 0.018832, remainingUSD: 99.981168, unlimited: false, requestCount: 16, expiresAt: nil))
        }
        view.selectedSection = .billing
        view.layoutSubtreeIfNeeded()
        let output = URL(fileURLWithPath: outputPath)
        try writePNG(of: view, to: output)
        return output
    }
    let scanner = CodexTokenScanner(rootURLs: AppSettings.logFolderURLs)
    let geminiScanner = GeminiTokenScanner(rootURLs: AppSettings.geminiLogFolderURLs)
    let claudeScanner = ClaudeTokenScanner(rootURLs: AppSettings.claudeLogFolderURLs)
    let section = requestedDetailsSection(from: arguments)
    let source = requestedDetailsSource(from: arguments) ?? .all
    let usesDemoData = arguments.contains("--demo-data")
    if !usesDemoData, section == .overview, source == .all || source == .claude {
        _ = ClaudeOAuthUsageRefresher.shared.refreshIfNeeded(store: ClaudeStatuslineStore())
    }
    var snapshot: DetailsSnapshot
    if usesDemoData {
        snapshot = DemoSnapshotFactory.detailsSnapshot(source: source)
    } else {
    let isInsightsSection = section == .insights
    let isModelRoutingSection = section == .modelRouting
    let canRenderWithoutUsage = isInsightsSection || isModelRoutingSection
    let accountUsage = !canRenderWithoutUsage && AppSettings.profileAPITotalsEnabled ? AccountUsageReader().read() : nil
    let resetCredits = canRenderWithoutUsage ? nil : RateLimitResetCreditsReader().read(timeout: 8)
    let codex: TokenReport
    let gemini: TokenReport
    let claude: TokenReport
    var combinedGeminiRepoInsightReports: [Int: RepoInsightsReport]?
    var combinedClaudeRepoInsightReports: [Int: RepoInsightsReport]?
    if canRenderWithoutUsage {
        codex = TokenReport(scannedAt: Date())
        gemini = TokenReport(scannedAt: Date())
        claude = TokenReport(scannedAt: Date())
    } else if section == .costs {
        // The quota-cycle page attributes local usage to each cycle, which
        // needs more than the one-week window the other sections use.
        codex = scanner.scan(days: 365, partition: .codex)
        let gDetails = geminiScanner.scanWithRepoInsights(days: 365, insightWindows: [7, 30, 90])
        gemini = gDetails.report
        combinedGeminiRepoInsightReports = gDetails.repoInsights
        let details = claudeScanner.scanWithRepoInsights(days: 365, insightWindows: [7, 30, 90])
        claude = details.report
        combinedClaudeRepoInsightReports = details.repoInsights
    } else if section == .reasoning || section == .combinationRanking || section == .models {
        // The ranking page can switch between 7/30/90 days and combines Codex
        // reasoning rows with Claude model totals from the same local window.
        // The model page defaults to the visible 90-day range selector.
        codex = scanner.scan(days: 90, partition: .codex)
        let gDetails = geminiScanner.scanWithRepoInsights(days: 90, insightWindows: [7, 30, 90])
        gemini = gDetails.report
        combinedGeminiRepoInsightReports = gDetails.repoInsights
        let details = claudeScanner.scanWithRepoInsights(days: 90, insightWindows: [7, 30, 90])
        claude = details.report
        combinedClaudeRepoInsightReports = details.repoInsights
    } else {
        codex = scanner.scan(window: .week, partition: .codex)
        let gDetails = geminiScanner.scanWithRepoInsights(days: 7, insightWindows: [7, 30, 90])
        gemini = gDetails.report
        combinedGeminiRepoInsightReports = gDetails.repoInsights
        let details = claudeScanner.scanWithRepoInsights(days: 7, insightWindows: [7, 30, 90])
        claude = details.report
        combinedClaudeRepoInsightReports = details.repoInsights
    }
    let apiDays = section == .costs ? 365 : ((section == .reasoning || section == .combinationRanking || section == .models) ? 90 : 7)
    let api = mergedTokenReport([
        scanner.scan(days: apiDays, partition: .api),
        ExternalAPIUsageStore.readReport(days: apiDays),
        OpenCodeTokenScanner.shared.scan(days: apiDays)
    ])
    let enabledSources = Set(AppSettings.visibleUsageSources)
    let all = mergedTokenReport([
        enabledSources.contains(.codex) ? codex : nil,
        enabledSources.contains(.gemini) ? gemini : nil,
        enabledSources.contains(.claude) ? claude : nil,
        enabledSources.contains(.api) ? api : nil
    ].compactMap { $0 })
    let recentCodex = canRenderWithoutUsage ? TokenReport() : scanner.scan(hours: 48, partition: .codex)
    let recentGemini = canRenderWithoutUsage ? TokenReport() : geminiScanner.scan(hours: 48)
    let recentClaude = canRenderWithoutUsage ? TokenReport() : claudeScanner.scan(hours: 48)
    let recentAPI = canRenderWithoutUsage ? TokenReport() : mergedTokenReport([
        scanner.scan(hours: 48, partition: .api),
        ExternalAPIUsageStore.readReport(hours: 48),
        OpenCodeTokenScanner.shared.scan(hours: 48)
    ])
    let recentAll = mergedTokenReport([
        enabledSources.contains(.codex) ? recentCodex : nil,
        enabledSources.contains(.gemini) ? recentGemini : nil,
        enabledSources.contains(.claude) ? recentClaude : nil,
        enabledSources.contains(.api) ? recentAPI : nil
    ].compactMap { $0 })
    let codexRepoInsightReports = isModelRoutingSection
        ? [:]
        : scanner.scanRepoInsights(windows: [7, 30, 90], partition: .codex)
    var apiRepoInsightReports = isModelRoutingSection
        ? [:]
        : scanner.scanRepoInsights(windows: [7, 30, 90], partition: .api)
    if !isModelRoutingSection {
        for days in [7, 30, 90] {
            guard var report = apiRepoInsightReports[days] else { continue }
            report.reasoning = mergedReasoningInsightsReports([
                report.reasoning,
                OpenCodeTokenScanner.shared.scanReasoningInsights(days: days)
            ])
            apiRepoInsightReports[days] = report
        }
    }
    let geminiRepoInsightReports = isModelRoutingSection
        ? [:]
        : (combinedGeminiRepoInsightReports ?? geminiScanner.scanRepoInsights(windows: [7, 30, 90]))
    let claudeRepoInsightReports = isModelRoutingSection
        ? [:]
        : (combinedClaudeRepoInsightReports ?? claudeScanner.scanRepoInsights(windows: [7, 30, 90]))
    let repoInsightReports = Dictionary(uniqueKeysWithValues: [7, 30, 90].map { days in
        let report = mergedRepoInsightsReport(
            [
                enabledSources.contains(.codex) ? (codexRepoInsightReports[days] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: days)) : nil,
                enabledSources.contains(.gemini) ? (geminiRepoInsightReports[days] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: days)) : nil,
                enabledSources.contains(.claude) ? (claudeRepoInsightReports[days] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: days)) : nil,
                enabledSources.contains(.api) ? (apiRepoInsightReports[days] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: days)) : nil
            ].compactMap { $0 },
            windowDays: days
        )
        return (days, report)
    })
    let repoInsights = repoInsightReports[90] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: 90)
    let codexRepoInsights = codexRepoInsightReports[90] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: 90)
    let geminiRepoInsights = geminiRepoInsightReports[90] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: 90)
    let claudeRepoInsights = claudeRepoInsightReports[90] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: 90)
    let apiRepoInsights = apiRepoInsightReports[90] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: 90)
    snapshot = DetailsSnapshot(
        all: all,
        codex: codex,
        gemini: gemini,
        claude: claude,
        api: api,
        recentAll: recentAll,
        recentCodex: recentCodex,
        recentGemini: recentGemini,
        recentClaude: recentClaude,
        recentAPI: recentAPI,
        modelAll: all,
        modelCodex: codex,
        modelGemini: gemini,
        modelClaude: claude,
        modelAPI: api,
        repoInsights: repoInsights,
        repoInsightReports: repoInsightReports,
        codexRepoInsights: codexRepoInsights,
        codexRepoInsightReports: codexRepoInsightReports,
        geminiRepoInsights: geminiRepoInsights,
        geminiRepoInsightReports: geminiRepoInsightReports,
        claudeRepoInsights: claudeRepoInsights,
        claudeRepoInsightReports: claudeRepoInsightReports,
        apiRepoInsights: apiRepoInsights,
        apiRepoInsightReports: apiRepoInsightReports,
        liveLimits: canRenderWithoutUsage ? [] : combinedLiveLimits(),
        serviceStatus: canRenderWithoutUsage ? nil : CodexServiceStatusReader().read(),
        costReferenceReport: source == .codex ? codex : all,
        accountUsage: accountUsage,
        resetCredits: resetCredits
    )
    }
    var redactor = SnapshotRedactor.requested(from: arguments) ? SnapshotRedactor() : nil
    if !usesDemoData, redactor != nil {
        snapshot = redactor!.redact(snapshot)
    }

    let outputURL = arguments
        .compactMap { argument -> URL? in
            guard argument.hasPrefix("--render-details=") else { return nil }
            return URL(fileURLWithPath: String(argument.dropFirst("--render-details=".count)))
        }
        .first ?? URL(fileURLWithPath: "/tmp/codex-token-meter-details.png")

    let renderWidth: CGFloat = arguments.compactMap { argument -> CGFloat? in
        guard argument.hasPrefix("--render-width=") else { return nil }
        guard let value = Double(String(argument.dropFirst("--render-width=".count))) else { return nil }
        return CGFloat(value)
    }.first ?? 1280
    let requestedRenderHeight: CGFloat? = arguments.compactMap { argument -> CGFloat? in
        guard argument.hasPrefix("--render-height=") else { return nil }
        guard let value = Double(String(argument.dropFirst("--render-height=".count))) else { return nil }
        return CGFloat(value)
    }.first
    let view = UsageDetailsView(frame: NSRect(x: 0, y: 0, width: renderWidth, height: requestedRenderHeight ?? 760))
    view.usesDemoData = usesDemoData
    view.includesEmptyContributionWeeksForDebug = arguments.contains("--include-empty-week-selection")
    let windowDays = arguments
        .compactMap { argument -> Int? in
            guard argument.hasPrefix("--insight-window=") else { return nil }
            return Int(argument.dropFirst("--insight-window=".count))
        }
        .first ?? 90
    let insightMode = arguments
        .compactMap { argument -> String? in
            guard argument.hasPrefix("--insight-mode=") else { return nil }
            return String(argument.dropFirst("--insight-mode=".count))
        }
        .first
    view.showSection(section, insightWindowDays: windowDays, source: source, insightMode: insightMode)
    if section == .settings,
       let rawSubsection = arguments.compactMap({ argument -> String? in
           guard argument.hasPrefix("--settings-subsection=") else { return nil }
           return String(argument.dropFirst("--settings-subsection=".count))
       }).first {
        switch rawSubsection {
        case "data": view.selectedSettingsSubsection = .data
        case "provider-costs": view.selectedSettingsSubsection = .providerCosts
        case "quota": view.selectedSettingsSubsection = .quota
        case "system": view.selectedSettingsSubsection = .system
        default: view.selectedSettingsSubsection = .appearance
        }
    }
    view.snapshot = snapshot
    if section == .overview {
        view.hoveredContributionDay = arguments
            .compactMap { argument -> String? in
                guard argument.hasPrefix("--contribution-hover-day=") else { return nil }
                return String(argument.dropFirst("--contribution-hover-day=".count))
            }
            .first
    }
    let modelSearch = arguments
        .compactMap { argument -> String? in
            guard argument.hasPrefix("--model-search=") else { return nil }
            return String(argument.dropFirst("--model-search=".count))
        }
        .first
    let modelSort = arguments
        .compactMap { argument -> String? in
            guard argument.hasPrefix("--model-sort=") else { return nil }
            return String(argument.dropFirst("--model-sort=".count))
        }
        .first
    if section == .models, modelSearch != nil || modelSort != nil {
        view.configureModelList(query: modelSearch, sort: modelSort)
    }
    if section == .modelRouting {
        if usesDemoData {
            view.modelRoutingControls.configureDemoSnapshot(DemoSnapshotFactory.modelRoutingSnapshot())
        }
        let routingPlatform = arguments
            .compactMap { argument -> ModelRoutingPlatform? in
                guard argument.hasPrefix("--model-routing-platform=") else { return nil }
                return ModelRoutingPlatform(
                    rawValue: String(argument.dropFirst("--model-routing-platform=".count))
                )
            }
            .first
        if let routingPlatform {
            view.modelRoutingControls.selectPlatform(routingPlatform)
        }
        let routingSearch = arguments
            .compactMap { argument -> String? in
                guard argument.hasPrefix("--model-routing-search=") else { return nil }
                return String(argument.dropFirst("--model-routing-search=".count))
            }
            .first
        let routingFilter = arguments
            .compactMap { argument -> String? in
                guard argument.hasPrefix("--model-routing-filter=") else { return nil }
                return String(argument.dropFirst("--model-routing-filter=".count))
            }
            .first
        if routingSearch != nil || routingFilter != nil {
            view.modelRoutingControls.configure(query: routingSearch, filter: routingFilter)
        }
        if arguments.contains("--model-routing-preview-unsaved") {
            view.configureModelRoutingPreviewUnsavedChange()
        }
    }
    if section == .reasoning || section == .combinationRanking {
        if let rawSort = arguments
            .compactMap({ argument -> String? in
                guard argument.hasPrefix("--ranking-sort=") else { return nil }
                return String(argument.dropFirst("--ranking-sort=".count))
            })
            .first {
            switch rawSort {
            case "model": view.selectedCombinationRankingSort = .model
            case "effort": view.selectedCombinationRankingSort = .effort
            default: break
            }
            view.isCombinationRankingSortAscending = arguments.contains("--ranking-sort-ascending")
        }
        if let rawMetric = arguments
            .compactMap({ argument -> String? in
                guard argument.hasPrefix("--ranking-metric=") else { return nil }
                return String(argument.dropFirst("--ranking-metric=".count))
            })
            .first {
            switch rawMetric {
            case "total", "tokens": view.selectedCombinationRankingMetric = .totalTokens
            case "cost", "total-cost", "cost-per-task": view.selectedCombinationRankingMetric = .totalCost
            default: view.selectedCombinationRankingMetric = .averageTokens
            }
        }
        if let rawModels = arguments
            .compactMap({ argument -> String? in
                guard argument.hasPrefix("--ranking-models=") else { return nil }
                return String(argument.dropFirst("--ranking-models=".count))
            })
            .first {
            view.selectedCombinationRankingModels = Set(rawModels.split(separator: ",").map(String.init))
            view.normalizeCombinationRankingSelection(snapshot: snapshot)
        }
        view.isCombinationRankingModelMenuOpen = arguments.contains("--ranking-open-model-menu")
        view.hoveredReasoningDay = arguments
            .compactMap { argument -> String? in
                guard argument.hasPrefix("--reasoning-hover-day=") else { return nil }
                return String(argument.dropFirst("--reasoning-hover-day=".count))
            }
            .first
    }
    if let weekStart = arguments
        .compactMap({ argument -> String? in
            guard argument.hasPrefix("--select-week=") else { return nil }
            return String(argument.dropFirst("--select-week=".count))
        })
        .first {
        view.selectCalendarWeek(startDay: weekStart)
    }
    if let month = arguments
        .compactMap({ argument -> String? in
            guard argument.hasPrefix("--select-month=") else { return nil }
            return String(argument.dropFirst("--select-month=".count))
        })
        .first {
        view.selectCalendarMonth(month)
    }
    if let months = arguments
        .compactMap({ argument -> [String]? in
            guard argument.hasPrefix("--select-months=") else { return nil }
            return String(argument.dropFirst("--select-months=".count)).split(separator: ",").map(String.init)
        })
        .first {
        view.selectCalendarMonths(months)
    }
    if let range = arguments
        .compactMap({ argument -> (String, String)? in
            guard argument.hasPrefix("--select-range=") else { return nil }
            let value = String(argument.dropFirst("--select-range=".count))
            let parts = value.split(separator: ",", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            return (parts[0], parts[1])
        })
        .first {
        view.selectCalendarRange(startDay: range.0, endDay: range.1)
    }
    if section == .hours {
        view.onHourlyDateRangeChanged = { start, end in
            let rangeCodex = scanner.scan(from: start, to: end, partition: .codex)
            let rangeGemini = geminiScanner.scan(from: start, to: end)
            let rangeClaude = claudeScanner.scan(from: start, to: end)
            let rangeAPI = mergedTokenReport([
                scanner.scan(from: start, to: end, partition: .api),
                ExternalAPIUsageStore.readReport(from: start, to: end),
                OpenCodeTokenScanner.shared.scan(from: start, to: end)
            ])
            let visibleSources = Set(AppSettings.visibleUsageSources)
            let rangeAll = mergedTokenReport([
                visibleSources.contains(.codex) ? rangeCodex : TokenReport(scannedAt: end),
                visibleSources.contains(.gemini) ? rangeGemini : TokenReport(scannedAt: end),
                visibleSources.contains(.claude) ? rangeClaude : TokenReport(scannedAt: end),
                visibleSources.contains(.api) ? rangeAPI : TokenReport(scannedAt: end)
            ])
            view.applyHourlyRangeReports(
                HourlyRangeReports(all: rangeAll, codex: rangeCodex, gemini: rangeGemini, claude: rangeClaude, api: rangeAPI),
                from: start,
                to: end
            )
        }
    }
    if let hourRange = arguments
        .compactMap({ argument -> Int? in
            guard argument.hasPrefix("--hour-range=") else { return nil }
            return Int(argument.dropFirst("--hour-range=".count))
        })
        .first {
        view.selectHourlyRange(hourRange)
    }
    if let hourDate = arguments
        .compactMap({ argument -> Date? in
            guard argument.hasPrefix("--hour-date=") else { return nil }
            let formatter = DateFormatter()
            formatter.calendar = appCalendar()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = appTimeZone()
            formatter.dateFormat = "yyyy-MM-dd"
            return formatter.date(from: String(argument.dropFirst("--hour-date=".count)))
        })
        .first {
        view.setHourlySelectedDate(hourDate)
    }
    if arguments.contains("--hide-empty-hours") {
        view.setHourlyEmptyBucketsHidden(true)
    }
    if section == .hours, arguments.contains("--hourly-refreshing") {
        view.beginHourlyRefresh()
    }
    if let hourOffsets = arguments
        .compactMap({ argument -> [Int]? in
            guard argument.hasPrefix("--select-hours=") else { return nil }
            return String(argument.dropFirst("--select-hours=".count))
                .split(separator: ",")
                .compactMap { Int($0) }
        })
        .first {
        view.selectCalendarHourOffsets(hourOffsets)
    }
    if section == .storage {
        let storage = usesDemoData ? DemoSnapshotFactory.storageSnapshot() : StorageScanner.scan()
        view.storageSnapshot = redactor != nil && !usesDemoData ? redactor!.redact(storage) : storage
        view.isStorageScanning = false
    }
    view.isLoading = false
    if section == .overview,
       let rawHoverSource = arguments
        .compactMap({ argument -> String? in
            guard argument.hasPrefix("--weekly-quota-hover=") else { return nil }
            return String(argument.dropFirst("--weekly-quota-hover=".count))
        })
        .first {
        view.hoveredWeeklyQuotaSource = QuotaViewOption.option(from: rawHoverSource)
        view.weeklyQuotaHoverPoint = arguments
            .compactMap({ argument -> CGPoint? in
                guard argument.hasPrefix("--weekly-quota-hover-point=") else { return nil }
                let value = String(argument.dropFirst("--weekly-quota-hover-point=".count))
                let parts = value.split(separator: ",", maxSplits: 1)
                guard parts.count == 2,
                      let x = Double(parts[0]),
                      let y = Double(parts[1]) else {
                    return nil
                }
                return CGPoint(x: x, y: y)
            })
            .first
    }
    let height = max(requestedRenderHeight ?? 760, view.preferredDocumentHeight(for: renderWidth))
    view.frame = NSRect(x: 0, y: 0, width: renderWidth, height: height)
    view.layoutSubtreeIfNeeded()
    if section == .overview,
       view.hoveredWeeklyQuotaSource != nil,
       view.weeklyQuotaHoverPoint != nil {
        view.updateWeeklyQuotaHoverOverlay()
    }
    try writePNG(of: view, to: outputURL)
    return outputURL
}
