import Foundation

// MARK: - Details Snapshot Cache

enum DetailsSnapshotCacheStore {
    // Version 13 adds Gemini reports and repo insights.
    // Version 12 expands the hourly page snapshot from 24 to 48 hours.
    private static let version = 13

    private struct Payload: Codable {
        let version: Int
        let writtenAt: Date
        let snapshot: DetailsSnapshot
    }

    static func read() -> DetailsSnapshot? {
        readWithFreshness(maxAge: .greatestFiniteMagnitude)?.snapshot
    }

    static func readWithFreshness(maxAge: TimeInterval, now: Date = Date()) -> (snapshot: DetailsSnapshot, isFresh: Bool)? {
        let url = AppSettings.detailsSnapshotCacheURL
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.version == version else {
            return nil
        }
        return (
            sanitized(payload.snapshot),
            now.timeIntervalSince(payload.writtenAt) <= maxAge
        )
    }

    static func isFresh(maxAge: TimeInterval, now: Date = Date()) -> Bool {
        let url = AppSettings.detailsSnapshotCacheURL
        guard let data = try? Data(contentsOf: url),
              let payload = try? JSONDecoder().decode(Payload.self, from: data),
              payload.version == version else {
            return false
        }
        return now.timeIntervalSince(payload.writtenAt) <= maxAge
    }

    static func write(_ snapshot: DetailsSnapshot) {
        let payload = Payload(version: version, writtenAt: Date(), snapshot: sanitized(snapshot))
        do {
            try FileManager.default.createDirectory(at: AppSettings.appSupportDirectoryURL, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(payload)
            try data.write(to: AppSettings.detailsSnapshotCacheURL, options: .atomic)
        } catch {
            NSLog("AI Token Meter details snapshot cache write failed: \(error.localizedDescription)")
        }
    }

    static func remove() {
        try? FileManager.default.removeItem(at: AppSettings.detailsSnapshotCacheURL)
    }

    private static func sanitized(_ snapshot: DetailsSnapshot) -> DetailsSnapshot {
        DetailsSnapshot(
            all: sanitized(snapshot.all),
            codex: sanitized(snapshot.codex),
            gemini: sanitized(snapshot.gemini),
            claude: sanitized(snapshot.claude),
            api: sanitized(snapshot.api),
            recentAll: sanitized(snapshot.recentAll),
            recentCodex: sanitized(snapshot.recentCodex),
            recentGemini: sanitized(snapshot.recentGemini),
            recentClaude: sanitized(snapshot.recentClaude),
            recentAPI: sanitized(snapshot.recentAPI),
            modelAll: snapshot.modelAll.map(sanitized),
            modelCodex: snapshot.modelCodex.map(sanitized),
            modelGemini: snapshot.modelGemini.map(sanitized),
            modelClaude: snapshot.modelClaude.map(sanitized),
            modelAPI: snapshot.modelAPI.map(sanitized),
            modelRangeStart: snapshot.modelRangeStart,
            modelRangeEnd: snapshot.modelRangeEnd,
            repoInsights: sanitized(snapshot.repoInsights),
            repoInsightReports: sanitize(snapshot.repoInsightReports),
            codexRepoInsights: sanitized(snapshot.codexRepoInsights),
            codexRepoInsightReports: sanitize(snapshot.codexRepoInsightReports),
            geminiRepoInsights: sanitized(snapshot.geminiRepoInsights),
            geminiRepoInsightReports: sanitize(snapshot.geminiRepoInsightReports),
            claudeRepoInsights: sanitized(snapshot.claudeRepoInsights),
            claudeRepoInsightReports: sanitize(snapshot.claudeRepoInsightReports),
            apiRepoInsights: sanitized(snapshot.apiRepoInsights),
            apiRepoInsightReports: sanitize(snapshot.apiRepoInsightReports),
            liveLimits: snapshot.liveLimits,
            serviceStatus: snapshot.serviceStatus,
            costReferenceReport: snapshot.costReferenceReport.map(sanitized),
            accountUsage: snapshot.accountUsage,
            resetCredits: snapshot.resetCredits
        )
    }

    private static func sanitized(_ report: TokenReport) -> TokenReport {
        var sanitized = report
        sanitized.topSessions = []
        return sanitized
    }

    private static func sanitize(_ reports: [Int: RepoInsightsReport]) -> [Int: RepoInsightsReport] {
        reports.mapValues(sanitized)
    }

    private static func sanitized(_ report: RepoInsightsReport) -> RepoInsightsReport {
        RepoInsightsReport(
            rows: report.rows.map(sanitized),
            scannedAt: report.scannedAt,
            windowDays: report.windowDays,
            reasoning: report.reasoning
        )
    }

    private static func sanitized(_ row: RepoInsight) -> RepoInsight {
        var sanitized = row
        let displayName = sanitizedRepoDisplayName(row.displayName)
        sanitized.key = displayName
        sanitized.displayName = displayName
        sanitized.primaryFolder = displayName
        sanitized.folders = []
        return sanitized
    }

    private static func sanitizedRepoDisplayName(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return value }
        let separators = CharacterSet(charactersIn: "/\\")
        let parts = trimmed
            .trimmingCharacters(in: separators)
            .components(separatedBy: separators)
            .filter { !$0.isEmpty && $0 != "~" && $0 != "." }
        return parts.last ?? trimmed
    }
}
