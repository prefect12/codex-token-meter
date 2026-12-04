import Cocoa
import Foundation
import SQLite3

// MARK: - Gemini / Antigravity Local Scanner

/// Read-only scanner for local Antigravity transcripts (`~/.gemini/antigravity*/brain/<id>/.system_generated/logs/transcript.jsonl`)
/// and Gemini CLI chat logs (`~/.gemini/tmp/<project>/chats/session-*.json*`).
///
/// Token accounting:
/// - Antigravity `transcript.jsonl` records per-step `input_tokens` (uncached/fresh input),
///   `cache_read_tokens` (cached input), and `output_tokens` on `PLANNER_RESPONSE` and `CHECKPOINT`
///   rows. Because `input_tokens` excludes `cache_read_tokens`, inclusive input is
///   `input_tokens + cache_read_tokens`, matching the `Usage` invariant (`freshInput = input - cachedInput`).
/// - Workspace paths are resolved read-only from `conversation_summaries.db` (if present) or
///   Gemini CLI's `.project_root` file. This scanner never writes to any Gemini/Antigravity files.
final class GeminiTokenScanner {
    private struct GeminiTurn {
        let timestamp: Date
        let key: String
    }

    private struct GeminiEvent {
        let timestamp: Date
        let usage: Usage
        let model: String
        let sessionID: String
        let eventID: String

        var key: String { "\(sessionID)|\(eventID)" }
    }

    private struct ParsedGeminiFile {
        let sessionID: String
        let cwd: String?
        let events: [GeminiEvent]
        let turns: [GeminiTurn]
    }

    private final class ParsedFileCacheEntry {
        let fileSize: Int
        let modifiedAt: Date
        let cwd: String?
        let parsed: ParsedGeminiFile

        init(fileSize: Int, modifiedAt: Date, cwd: String?, parsed: ParsedGeminiFile) {
            self.fileSize = fileSize
            self.modifiedAt = modifiedAt
            self.cwd = cwd
            self.parsed = parsed
        }
    }

    private struct WorkspaceMapCache {
        let fingerprint: String
        let map: [String: String]
    }

    private struct RepoConversation {
        var cwd: String?
        var conversations = 1
        var turns = 0
        var tokens: Int64 = 0
        var completedTurns = 0
        var activeDays: Set<String> = []
        var days: [String: RepoInsightDay] = [:]
        var hours: [Int: RepoInsightHour] = [:]
    }

    private struct RepoAccumulator {
        let key: String
        let displayName: String
        var primaryFolder: String
        var folders: Set<String> = []
        var conversations = 0
        var turns = 0
        var tokens: Int64 = 0
        var completedTurns = 0
        var activeDays: Set<String> = []
        var turnBuckets = RepoInsightTurnBuckets()
        var compressionBuckets = RepoInsightCompressionBuckets()
        var days: [String: RepoInsightDay] = [:]
        var hours: [Int: RepoInsightHour] = [:]

        mutating func add(_ conversation: RepoConversation) {
            conversations += conversation.conversations
            turns += conversation.turns
            tokens += conversation.tokens
            completedTurns += conversation.completedTurns
            if let cwd = conversation.cwd {
                folders.insert(cwd)
                if primaryFolder == "(unknown)" {
                    primaryFolder = cwd
                }
            }
            activeDays.formUnion(conversation.activeDays)

            switch conversation.turns {
            case ..<10:
                turnBuckets.short += 1
            case 10...40:
                turnBuckets.medium += 1
            case 41...100:
                turnBuckets.long += 1
            default:
                turnBuckets.extraLong += 1
            }
            compressionBuckets.zero += 1

            for day in conversation.days.values {
                var existing = days[day.day] ?? RepoInsightDay(day: day.day, conversations: 0, turns: 0, compressions: 0)
                existing.conversations += day.conversations
                existing.turns += day.turns
                existing.compressions += day.compressions
                days[day.day] = existing
            }

            for hour in conversation.hours.values {
                var existing = hours[hour.hour] ?? RepoInsightHour(hour: hour.hour, conversations: 0, turns: 0, tokens: 0)
                existing.conversations += hour.conversations
                existing.turns += hour.turns
                existing.tokens += hour.tokens
                hours[hour.hour] = existing
            }
        }

        func repoInsight() -> RepoInsight {
            RepoInsight(
                key: key,
                displayName: displayName,
                primaryFolder: primaryFolder,
                folders: folders,
                conversations: conversations,
                turns: turns,
                compressions: 0,
                tokens: tokens,
                conversationsWithCompression: 0,
                longestTurns: turns,
                longestTokens: tokens,
                maxCompressions: 0,
                abortedTurns: 0,
                completedTurns: completedTurns,
                activeDays: activeDays,
                turnBuckets: turnBuckets,
                compressionBuckets: compressionBuckets,
                days: days.values.sorted { $0.day < $1.day },
                hours: hours.values.sorted { $0.hour < $1.hour }
            )
        }
    }

    private let rootURLs: [URL]
    private let isoFractionalFormatter: ISO8601DateFormatter
    private let isoBasicFormatter: ISO8601DateFormatter
    private let dayFormatter: DateFormatter
    private let calendar: Calendar
    private let parsedFileCache: NSCache<NSString, ParsedFileCacheEntry>
    private let workspaceLock = NSLock()
    private var workspaceMapCache: WorkspaceMapCache?

    init(rootURLs: [URL] = AppSettings.geminiLogFolderURLs) {
        self.rootURLs = Self.uniqueRootURLs(rootURLs)
        self.isoFractionalFormatter = ISO8601DateFormatter()
        self.isoFractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        self.isoBasicFormatter = ISO8601DateFormatter()
        self.isoBasicFormatter.formatOptions = [.withInternetDateTime]
        self.dayFormatter = DateFormatter()
        self.dayFormatter.locale = Locale(identifier: "en_US_POSIX")
        self.dayFormatter.timeZone = appTimeZone()
        self.dayFormatter.dateFormat = "yyyy-MM-dd"
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = appTimeZone()
        self.calendar = calendar
        let parsedFileCache = NSCache<NSString, ParsedFileCacheEntry>()
        parsedFileCache.countLimit = 2_000
        parsedFileCache.totalCostLimit = 192 * 1_024 * 1_024
        self.parsedFileCache = parsedFileCache
    }

    var rootPaths: [String] {
        rootURLs.map(\.path)
    }

    func scan(window: WindowOption) -> TokenReport {
        let now = Date()
        switch window {
        case .day:
            return scan(start: now.addingTimeInterval(-24 * 3600), now: now, fillDayCount: nil)
        case .week:
            let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -6, to: now) ?? now)
            return scan(start: start, now: now, fillDayCount: 7)
        case .month:
            let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -29, to: now) ?? now)
            return scan(start: start, now: now, fillDayCount: 30)
        }
    }

    func scan(hours: Int) -> TokenReport {
        let now = Date()
        return scan(start: now.addingTimeInterval(TimeInterval(-max(hours, 1) * 3600)), now: now, fillDayCount: nil)
    }

    func scan(days: Int) -> TokenReport {
        let now = Date()
        let dayCount = max(days, 1)
        let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(dayCount - 1), to: now) ?? now)
        return scan(start: start, now: now, fillDayCount: dayCount)
    }

    func scan(from start: Date, to end: Date = Date()) -> TokenReport {
        scan(start: start, now: end, fillDayCount: nil)
    }

    func scanWithRepoInsights(days: Int, insightWindows: [Int]) -> (report: TokenReport, repoInsights: [Int: RepoInsightsReport]) {
        let now = Date()
        let dayCount = max(days, 1)
        let start = calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(dayCount - 1), to: now) ?? now)
        let windowDays = Array(Set(insightWindows.map { max($0, 1) })).sorted()
        let starts = Dictionary(uniqueKeysWithValues: windowDays.map { days in
            (days, calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(days - 1), to: now) ?? now))
        })
        let fileStart = min(start, starts.values.min() ?? start)
        var aggregateByWindow: [Int: [String: RepoAccumulator]] = [:]
        let report = scan(start: start, now: now, fillDayCount: dayCount, fileStart: fileStart) { parsed in
            self.accumulateRepoInsights(
                parsed: parsed,
                starts: starts,
                now: now,
                aggregateByWindow: &aggregateByWindow
            )
        }
        return (
            report,
            repoInsightsReports(aggregateByWindow: aggregateByWindow, windowDays: windowDays, now: now)
        )
    }

    func scanRepoInsights(days: Int = 90) -> RepoInsightsReport {
        let windowDays = max(days, 1)
        return scanRepoInsights(windows: [windowDays])[windowDays] ?? RepoInsightsReport(rows: [], scannedAt: Date(), windowDays: windowDays)
    }

    func scanRepoInsights(windows: [Int]) -> [Int: RepoInsightsReport] {
        let now = Date()
        let windowDays = Array(Set(windows.map { max($0, 1) })).sorted()
        guard !windowDays.isEmpty else { return [:] }
        let starts = Dictionary(uniqueKeysWithValues: windowDays.map { days in
            (days, calendar.startOfDay(for: calendar.date(byAdding: .day, value: -(days - 1), to: now) ?? now))
        })
        let earliestStart = starts.values.min() ?? now
        let workspaceMap = loadWorkspaceMap()
        var aggregateByWindow: [Int: [String: RepoAccumulator]] = [:]

        for fileURL in logFiles(modifiedSince: earliestStart) {
            accumulateRepoInsights(
                parsed: cachedParse(fileURL: fileURL, workspaceMap: workspaceMap),
                starts: starts,
                now: now,
                aggregateByWindow: &aggregateByWindow
            )
        }

        return repoInsightsReports(aggregateByWindow: aggregateByWindow, windowDays: windowDays, now: now)
    }

    private func accumulateRepoInsights(
        parsed: ParsedGeminiFile,
        starts: [Int: Date],
        now: Date,
        aggregateByWindow: inout [Int: [String: RepoAccumulator]]
    ) {
        for (days, start) in starts {
            let conversation = repoConversation(from: parsed, start: start, now: now)
            guard conversation.turns > 0 || conversation.tokens > 0 else { continue }
            let cwd = conversation.cwd ?? "(unknown)"
            let key = repoInsightKey(for: cwd)
            var rows = aggregateByWindow[days] ?? [:]
            var accumulator = rows[key] ?? RepoAccumulator(key: key, displayName: repoInsightDisplayName(for: key), primaryFolder: cwd)
            accumulator.add(conversation)
            rows[key] = accumulator
            aggregateByWindow[days] = rows
        }
    }

    private func repoInsightsReports(
        aggregateByWindow: [Int: [String: RepoAccumulator]],
        windowDays: [Int],
        now: Date
    ) -> [Int: RepoInsightsReport] {
        Dictionary(uniqueKeysWithValues: windowDays.map { days in
            let rows = (aggregateByWindow[days] ?? [:]).values
                .map { $0.repoInsight() }
                .sorted {
                    if $0.conversations != $1.conversations {
                        return $0.conversations > $1.conversations
                    }
                    if $0.tokens != $1.tokens {
                        return $0.tokens > $1.tokens
                    }
                    return $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending
                }
            return (days, RepoInsightsReport(rows: rows, scannedAt: now, windowDays: days))
        })
    }

    private func scan(
        start: Date,
        now: Date,
        fillDayCount: Int?,
        fileStart: Date? = nil,
        parsedFileHandler: ((ParsedGeminiFile) -> Void)? = nil
    ) -> TokenReport {
        var report = TokenReport(scannedAt: now)
        var seenEvents = Set<String>()
        var seenTurns = Set<String>()
        var sessionIDs = Set<String>()
        var dayBuckets: [String: Usage] = [:]
        var dayTurns: [String: Int] = [:]
        var daySessionIDs: [String: Set<String>] = [:]
        var dayEvents: [String: Int] = [:]
        var dayModelBuckets: [String: [String: Usage]] = [:]
        var dayModelTurns: [String: [String: Int]] = [:]
        var dayModelEvents: [String: [String: Int]] = [:]
        var dayModelSessions: [String: [String: Int]] = [:]
        var hourBuckets: [Date: Usage] = [:]
        var hourTurns: [Date: Int] = [:]
        var hourModelBuckets: [Date: [String: Usage]] = [:]
        var hourModelTurns: [Date: [String: Int]] = [:]
        var hourModelEvents: [Date: [String: Int]] = [:]
        var hourModelSessions: [Date: [String: Int]] = [:]
        var modelBuckets: [String: Usage] = [:]
        var modelTurns: [String: Int] = [:]
        var modelEvents: [String: Int] = [:]
        var modelSessions: [String: Int] = [:]
        var sessions: [SessionUsage] = []
        let workspaceMap = loadWorkspaceMap()

        for fileURL in logFiles(modifiedSince: fileStart ?? start) {
            let parsed = cachedParse(fileURL: fileURL, workspaceMap: workspaceMap)
            parsedFileHandler?(parsed)
            var sessionUsage = Usage()
            var sessionTurns = 0
            var sessionModels = Set<String>()
            var sessionDayModels: [String: Set<String>] = [:]
            var sessionHourModels: [Date: Set<String>] = [:]
            var sessionDays = Set<String>()
            var lastEvent = now
            var hasActivity = false
            let attributedTurns = attributedModelTurns(turns: parsed.turns, events: parsed.events)

            for turn in parsed.turns where turn.timestamp >= start && turn.timestamp <= now {
                guard seenTurns.insert(turn.key).inserted else { continue }
                hasActivity = true
                sessionTurns += 1
                let day = dayFormatter.string(from: turn.timestamp)
                let hour = calendar.dateInterval(of: .hour, for: turn.timestamp)?.start ?? turn.timestamp
                sessionDays.insert(day)
                dayTurns[day, default: 0] += 1
                if let modelName = attributedTurns[turn.key] {
                    modelTurns[modelName, default: 0] += 1
                    var turnsForDay = dayModelTurns[day] ?? [:]
                    turnsForDay[modelName, default: 0] += 1
                    dayModelTurns[day] = turnsForDay
                    hourModelTurns[hour, default: [:]][modelName, default: 0] += 1
                }
                hourTurns[hour, default: 0] += 1
            }

            for event in parsed.events where event.timestamp >= start && event.timestamp <= now {
                guard seenEvents.insert(event.key).inserted else { continue }
                hasActivity = true
                lastEvent = event.timestamp
                sessionUsage.add(event.usage)
                sessionModels.insert(event.model)

                var modelUsage = modelBuckets[event.model] ?? Usage()
                modelUsage.add(event.usage)
                modelBuckets[event.model] = modelUsage
                modelEvents[event.model, default: 0] += 1

                let day = dayFormatter.string(from: event.timestamp)
                sessionDays.insert(day)
                dayEvents[day, default: 0] += 1
                sessionDayModels[day, default: []].insert(event.model)
                var dayUsage = dayBuckets[day] ?? Usage()
                dayUsage.add(event.usage)
                dayBuckets[day] = dayUsage

                var dayModels = dayModelBuckets[day] ?? [:]
                var dayModelUsage = dayModels[event.model] ?? Usage()
                dayModelUsage.add(event.usage)
                dayModels[event.model] = dayModelUsage
                dayModelBuckets[day] = dayModels

                var dayEventsForModel = dayModelEvents[day] ?? [:]
                dayEventsForModel[event.model, default: 0] += 1
                dayModelEvents[day] = dayEventsForModel

                let hour = calendar.dateInterval(of: .hour, for: event.timestamp)?.start ?? event.timestamp
                var hourUsage = hourBuckets[hour] ?? Usage()
                hourUsage.add(event.usage)
                hourBuckets[hour] = hourUsage
                var hourModels = hourModelBuckets[hour] ?? [:]
                var hourModelUsage = hourModels[event.model] ?? Usage()
                hourModelUsage.add(event.usage)
                hourModels[event.model] = hourModelUsage
                hourModelBuckets[hour] = hourModels
                hourModelEvents[hour, default: [:]][event.model, default: 0] += 1
                sessionHourModels[hour, default: []].insert(event.model)
            }

            guard hasActivity else { continue }
            sessionIDs.insert(parsed.sessionID)
            for day in sessionDays {
                daySessionIDs[day, default: []].insert(parsed.sessionID)
            }
            report.turns += sessionTurns
            report.usage.add(sessionUsage)
            sessions.append(SessionUsage(path: fileURL.path, lastEvent: lastEvent, turns: sessionTurns, usage: sessionUsage))
            for model in sessionModels {
                modelSessions[model, default: 0] += 1
            }
            for (day, models) in sessionDayModels {
                var sessionsForDay = dayModelSessions[day] ?? [:]
                for model in models {
                    sessionsForDay[model, default: 0] += 1
                }
                dayModelSessions[day] = sessionsForDay
            }
            for (hour, models) in sessionHourModels {
                for model in models {
                    hourModelSessions[hour, default: [:]][model, default: 0] += 1
                }
            }
        }

        report.sessions = sessionIDs.count
        report.events = seenEvents.count
        let days: Set<String>
        if let fillDayCount {
            days = Set((0..<fillDayCount).compactMap { offset in
                calendar.date(byAdding: .day, value: offset, to: start).map { dayFormatter.string(from: $0) }
            })
        } else {
            days = Set(dayBuckets.keys).union(dayTurns.keys)
        }
        report.byDay = days
            .map { day in
                let models = (dayModelBuckets[day] ?? [:]).map { name, usage in
                    ModelUsage(
                        name: name,
                        usage: usage,
                        turns: dayModelTurns[day]?[name] ?? 0,
                        events: dayModelEvents[day]?[name] ?? 0,
                        sessions: dayModelSessions[day]?[name] ?? 0
                    )
                }
                .sorted { $0.usage.total > $1.usage.total }
                return DayUsage(
                    day: day,
                    usage: dayBuckets[day] ?? Usage(),
                    turns: dayTurns[day] ?? 0,
                    sessions: daySessionIDs[day]?.count ?? 0,
                    events: dayEvents[day] ?? 0,
                    modelBreakdown: models
                )
            }
            .sorted { $0.day < $1.day }
        let hours = Set(hourBuckets.keys).union(hourTurns.keys)
        report.byHour = hours
            .map { hour in
                let models = (hourModelBuckets[hour] ?? [:]).map { name, usage in
                    ModelUsage(
                        name: name,
                        usage: usage,
                        turns: hourModelTurns[hour]?[name] ?? 0,
                        events: hourModelEvents[hour]?[name] ?? 0,
                        sessions: hourModelSessions[hour]?[name] ?? 0
                    )
                }
                .sorted { $0.usage.total > $1.usage.total }
                return HourUsage(hour: hour, usage: hourBuckets[hour] ?? Usage(), turns: hourTurns[hour] ?? 0, modelBreakdown: models)
            }
            .sorted { $0.hour < $1.hour }
        report.modelBreakdown = modelBuckets.map { name, usage in
            ModelUsage(name: name, usage: usage, turns: modelTurns[name] ?? 0, events: modelEvents[name] ?? 0, sessions: modelSessions[name] ?? 0)
        }
        .sorted { $0.usage.total > $1.usage.total }
        report.topSessions = sessions.sorted { $0.usage.total > $1.usage.total }.prefix(8).map { $0 }
        return report
    }

    private func cachedParse(fileURL: URL, workspaceMap: [String: String]) -> ParsedGeminiFile {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        let values = try? fileURL.resourceValues(forKeys: keys)
        let fileSize = values?.fileSize ?? 0
        let modifiedAt = values?.contentModificationDate ?? .distantPast
        let sessionHint = conversationID(for: fileURL)
        let resolvedCWD = workspaceMap[sessionHint] ?? geminiCLIProjectRoot(for: fileURL)
        let cacheKey = (fileURL.path as NSString).standardizingPath as NSString
        if let cached = parsedFileCache.object(forKey: cacheKey),
           cached.fileSize == fileSize,
           cached.modifiedAt == modifiedAt,
           cached.cwd == resolvedCWD {
            return cached.parsed
        }
        let parsed = parse(fileURL: fileURL, sessionHint: sessionHint, resolvedCWD: resolvedCWD)
        parsedFileCache.setObject(
            ParsedFileCacheEntry(fileSize: fileSize, modifiedAt: modifiedAt, cwd: resolvedCWD, parsed: parsed),
            forKey: cacheKey,
            cost: max(fileSize, 1)
        )
        return parsed
    }

    private func repoConversation(from parsed: ParsedGeminiFile, start: Date, now: Date) -> RepoConversation {
        var conversation = RepoConversation(cwd: parsed.cwd)
        var seenEventKeys = Set<String>()
        var seenTurnKeys = Set<String>()
        for turn in parsed.turns where turn.timestamp >= start && turn.timestamp <= now {
            guard seenTurnKeys.insert(turn.key).inserted else { continue }
            conversation.turns += 1
            let day = dayFormatter.string(from: turn.timestamp)
            conversation.activeDays.insert(day)
            var row = conversation.days[day] ?? RepoInsightDay(day: day, conversations: 0, turns: 0, compressions: 0)
            row.turns += 1
            conversation.days[day] = row
            let hour = calendar.component(.hour, from: turn.timestamp)
            var hourRow = conversation.hours[hour] ?? RepoInsightHour(hour: hour, conversations: 1, turns: 0, tokens: 0)
            hourRow.turns += 1
            conversation.hours[hour] = hourRow
        }
        for event in parsed.events where event.timestamp >= start && event.timestamp <= now {
            guard seenEventKeys.insert(event.key).inserted else { continue }
            conversation.tokens += event.usage.total
            conversation.completedTurns += 1
            let day = dayFormatter.string(from: event.timestamp)
            conversation.activeDays.insert(day)
            let hour = calendar.component(.hour, from: event.timestamp)
            var hourRow = conversation.hours[hour] ?? RepoInsightHour(hour: hour, conversations: 1, turns: 0, tokens: 0)
            hourRow.tokens += event.usage.total
            conversation.hours[hour] = hourRow
        }
        for day in conversation.activeDays {
            var row = conversation.days[day] ?? RepoInsightDay(day: day, conversations: 0, turns: 0, compressions: 0)
            row.conversations = 1
            conversation.days[day] = row
        }
        return conversation
    }

    private func parse(fileURL: URL, sessionHint: String, resolvedCWD: String?) -> ParsedGeminiFile {
        if fileURL.lastPathComponent == "transcript.jsonl" {
            return parseAntigravityTranscript(fileURL: fileURL, sessionID: sessionHint, cwd: resolvedCWD)
        }
        return parseGeminiCLISession(fileURL: fileURL, sessionHint: sessionHint, cwd: resolvedCWD)
    }

    private func parseAntigravityTranscript(fileURL: URL, sessionID: String, cwd: String?) -> ParsedGeminiFile {
        guard let data = try? Data(contentsOf: fileURL, options: [.mappedIfSafe]),
              let text = String(data: data, encoding: .utf8) else {
            return ParsedGeminiFile(sessionID: sessionID, cwd: cwd, events: [], turns: [])
        }

        var eventsByKey: [String: GeminiEvent] = [:]
        var turns: [GeminiTurn] = []
        var lastSeenModel: String?
        var lineIndex = 0

        for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
            lineIndex += 1
            guard let lineData = String(line).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }

            if let model = (object["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !model.isEmpty {
                lastSeenModel = model
            }

            guard let timestampString = object["created_at"] as? String,
                  let timestamp = parseDate(timestampString) else {
                continue
            }

            let stepID: String
            if let stepIndex = object["step_index"] as? Int {
                stepID = String(stepIndex)
            } else if let stepIndex = object["step_index"] as? Int64 {
                stepID = String(stepIndex)
            } else {
                stepID = "line-\(lineIndex)"
            }

            let type = (object["type"] as? String) ?? ""
            if type == "USER_INPUT" {
                turns.append(GeminiTurn(timestamp: timestamp, key: "\(sessionID)|\(stepID)"))
                continue
            }

            let freshInput = int64(object["input_tokens"])
            let cacheRead = int64(object["cache_read_tokens"])
            let output = int64(object["output_tokens"])
            let reasoningOutput = int64(object["thought_tokens"] ?? object["thinking_tokens"])
            let totalInput = freshInput + cacheRead
            let total = totalInput + output
            guard total > 0 || totalInput > 0 || output > 0 else { continue }

            let model = (object["model"] as? String).flatMap { value -> String? in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            } ?? lastSeenModel ?? "Gemini"

            let usage = Usage(
                input: totalInput,
                cachedInput: cacheRead,
                output: output,
                reasoningOutput: reasoningOutput,
                total: total
            )
            let event = GeminiEvent(
                timestamp: timestamp,
                usage: usage,
                model: model,
                sessionID: sessionID,
                eventID: stepID
            )
            if let existing = eventsByKey[event.key] {
                if event.usage.total >= existing.usage.total {
                    eventsByKey[event.key] = event
                }
            } else {
                eventsByKey[event.key] = event
            }
        }

        let events = eventsByKey.values.sorted { $0.timestamp < $1.timestamp }
        return ParsedGeminiFile(sessionID: sessionID, cwd: cwd, events: events, turns: turns)
    }

    private func parseGeminiCLISession(fileURL: URL, sessionHint: String, cwd: String?) -> ParsedGeminiFile {
        guard let data = try? Data(contentsOf: fileURL, options: [.mappedIfSafe]) else {
            return ParsedGeminiFile(sessionID: sessionHint, cwd: cwd, events: [], turns: [])
        }

        var sessionID = sessionHint
        var eventsByKey: [String: GeminiEvent] = [:]
        var turns: [GeminiTurn] = []

        func ingestMessage(_ message: [String: Any], fallbackIndex: Int) {
            guard let timestampString = message["timestamp"] as? String,
                  let timestamp = parseDate(timestampString) else {
                return
            }
            let messageID = (message["id"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "msg-\(fallbackIndex)"
            let type = ((message["type"] as? String) ?? "").lowercased()
            if type == "user" {
                turns.append(GeminiTurn(timestamp: timestamp, key: "\(sessionID)|\(messageID)"))
                return
            }
            guard let tokens = message["tokens"] as? [String: Any] else { return }
            let inputRaw = int64(tokens["input"])
            let cached = int64(tokens["cached"])
            let output = int64(tokens["output"])
            let thoughts = int64(tokens["thoughts"])
            let tool = int64(tokens["tool"])
            let totalInput = max(inputRaw, cached)
            let totalOutput = output + thoughts + tool
            let total = max(int64(tokens["total"]), totalInput + totalOutput)
            guard total > 0 || totalInput > 0 || totalOutput > 0 else { return }
            let model = (message["model"] as? String).flatMap { value -> String? in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            } ?? "Gemini"
            let usage = Usage(
                input: totalInput,
                cachedInput: min(cached, totalInput),
                output: totalOutput,
                reasoningOutput: thoughts,
                total: total
            )
            let event = GeminiEvent(timestamp: timestamp, usage: usage, model: model, sessionID: sessionID, eventID: messageID)
            if let existing = eventsByKey[event.key] {
                if event.usage.total >= existing.usage.total {
                    eventsByKey[event.key] = event
                }
            } else {
                eventsByKey[event.key] = event
            }
        }

        if fileURL.pathExtension.lowercased() == "json",
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let id = root["sessionId"] as? String, !id.isEmpty {
                sessionID = id
            }
            if let messages = root["messages"] as? [[String: Any]] {
                for (index, message) in messages.enumerated() {
                    ingestMessage(message, fallbackIndex: index)
                }
            }
        } else if let text = String(data: data, encoding: .utf8) {
            var lineIndex = 0
            for line in text.split(separator: "\n", omittingEmptySubsequences: true) {
                lineIndex += 1
                guard let lineData = String(line).data(using: .utf8),
                      let object = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                    continue
                }
                if let id = object["sessionId"] as? String, !id.isEmpty {
                    sessionID = id
                }
                if let setObj = object["$set"] as? [String: Any],
                   let messages = setObj["messages"] as? [[String: Any]] {
                    for (index, message) in messages.enumerated() {
                        ingestMessage(message, fallbackIndex: lineIndex * 1000 + index)
                    }
                    continue
                }
                ingestMessage(object, fallbackIndex: lineIndex)
            }
        }

        let events = eventsByKey.values.sorted { $0.timestamp < $1.timestamp }
        return ParsedGeminiFile(sessionID: sessionID, cwd: cwd, events: events, turns: turns)
    }

    private func attributedModelTurns(turns: [GeminiTurn], events: [GeminiEvent]) -> [String: String] {
        let sortedTurns = turns.sorted { $0.timestamp < $1.timestamp }
        let sortedEvents = events.sorted { $0.timestamp < $1.timestamp }
        guard !sortedTurns.isEmpty, !sortedEvents.isEmpty else { return [:] }

        var result: [String: String] = [:]
        var eventIndex = 0
        for (turnIndex, turn) in sortedTurns.enumerated() {
            let nextTurn = turnIndex + 1 < sortedTurns.count ? sortedTurns[turnIndex + 1].timestamp : .distantFuture
            while eventIndex < sortedEvents.count && sortedEvents[eventIndex].timestamp < turn.timestamp {
                eventIndex += 1
            }

            var usageByModel: [String: Int64] = [:]
            var scanIndex = eventIndex
            while scanIndex < sortedEvents.count && sortedEvents[scanIndex].timestamp < nextTurn {
                let event = sortedEvents[scanIndex]
                usageByModel[event.model, default: 0] += max(event.usage.total, 1)
                scanIndex += 1
            }
            if let modelName = usageByModel.max(by: { $0.value < $1.value })?.key {
                result[turn.key] = modelName
            }
            eventIndex = scanIndex
        }
        return result
    }

    private func logFiles(modifiedSince start: Date) -> [URL] {
        var files: [URL] = []
        var seen = Set<String>()
        let fm = FileManager.default

        for rootURL in rootURLs {
            guard fm.fileExists(atPath: rootURL.path) else { continue }
            // Case 1: Antigravity brain root (~/.gemini/antigravity*/brain)
            if rootURL.lastPathComponent == "brain" {
                let entries = (try? fm.contentsOfDirectory(at: rootURL, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])) ?? []
                for conversationDir in entries {
                    let transcriptURL = conversationDir
                        .appendingPathComponent(".system_generated", isDirectory: true)
                        .appendingPathComponent("logs", isDirectory: true)
                        .appendingPathComponent("transcript.jsonl")
                    guard fm.fileExists(atPath: transcriptURL.path) else { continue }
                    let values = try? transcriptURL.resourceValues(forKeys: [.contentModificationDateKey])
                    if let modifiedAt = values?.contentModificationDate, modifiedAt < start {
                        continue
                    }
                    let key = (transcriptURL.path as NSString).standardizingPath
                    if seen.insert(key).inserted {
                        files.append(transcriptURL)
                    }
                }
                continue
            }

            // Case 2: Gemini CLI tmp root (~/.gemini/tmp) or custom folder
            if let enumerator = fm.enumerator(
                at: rootURL,
                includingPropertiesForKeys: [.isRegularFileKey, .contentModificationDateKey],
                options: [.skipsPackageDescendants]
            ) {
                for case let url as URL in enumerator {
                    let name = url.lastPathComponent
                    let isAntigravityTranscript = name == "transcript.jsonl"
                        && url.deletingLastPathComponent().lastPathComponent == "logs"
                        && url.deletingLastPathComponent().deletingLastPathComponent().lastPathComponent == ".system_generated"
                    let isGeminiCLISession = url.deletingLastPathComponent().lastPathComponent == "chats"
                        && name.hasPrefix("session-")
                        && (url.pathExtension.lowercased() == "jsonl" || url.pathExtension.lowercased() == "json")
                    guard isAntigravityTranscript || isGeminiCLISession else { continue }
                    let values = try? url.resourceValues(forKeys: [.contentModificationDateKey])
                    if let modifiedAt = values?.contentModificationDate, modifiedAt < start {
                        continue
                    }
                    let key = (url.path as NSString).standardizingPath
                    if seen.insert(key).inserted {
                        files.append(url)
                    }
                }
            }
        }

        return files.sorted { $0.path < $1.path }
    }

    private func conversationID(for fileURL: URL) -> String {
        if fileURL.lastPathComponent == "transcript.jsonl" {
            // <brain>/<conversation_id>/.system_generated/logs/transcript.jsonl
            return fileURL
                .deletingLastPathComponent() // logs
                .deletingLastPathComponent() // .system_generated
                .deletingLastPathComponent() // <conversation_id>
                .lastPathComponent
        }
        return fileURL.deletingPathExtension().lastPathComponent
    }

    private func geminiCLIProjectRoot(for fileURL: URL) -> String? {
        guard fileURL.deletingLastPathComponent().lastPathComponent == "chats" else { return nil }
        let projectRootFile = fileURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent(".project_root")
        guard let raw = try? String(contentsOf: projectRootFile, encoding: .utf8) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func loadWorkspaceMap() -> [String: String] {
        let dbURLs = candidateSummaryDBURLs()
        let fingerprint = dbURLs.map { url -> String in
            let walURL = URL(fileURLWithPath: url.path + "-wal")
            let dbMeta = fileMeta(url)
            let walMeta = fileMeta(walURL)
            return "\(url.path)|\(dbMeta)|\(walMeta)"
        }.joined(separator: ";")

        workspaceLock.lock()
        if let cached = workspaceMapCache, cached.fingerprint == fingerprint {
            workspaceLock.unlock()
            return cached.map
        }
        workspaceLock.unlock()

        var map: [String: String] = [:]
        for dbURL in dbURLs {
            var db: OpaquePointer?
            guard sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
                  let db else {
                if let db { sqlite3_close(db) }
                continue
            }
            defer { sqlite3_close(db) }
            sqlite3_busy_timeout(db, 150)

            var stmt: OpaquePointer?
            let sql = "SELECT conversation_id, workspace_uris FROM conversation_summaries WHERE workspace_uris IS NOT NULL AND workspace_uris != ''"
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt {
                defer { sqlite3_finalize(stmt) }
                while sqlite3_step(stmt) == SQLITE_ROW {
                    guard let idPtr = sqlite3_column_text(stmt, 0),
                          let urisPtr = sqlite3_column_text(stmt, 1) else {
                        continue
                    }
                    let id = String(cString: idPtr)
                    let urisRaw = String(cString: urisPtr)
                    if let path = firstWorkspacePath(from: urisRaw) {
                        map[id] = path
                    }
                }
            }
        }

        workspaceLock.lock()
        workspaceMapCache = WorkspaceMapCache(fingerprint: fingerprint, map: map)
        workspaceLock.unlock()
        return map
    }

    private func candidateSummaryDBURLs() -> [URL] {
        var urls: [URL] = []
        var seen = Set<String>()
        let fm = FileManager.default
        for rootURL in rootURLs {
            let parent = rootURL.lastPathComponent == "brain" ? rootURL.deletingLastPathComponent() : rootURL
            let candidate = parent.appendingPathComponent("conversation_summaries.db")
            let key = (candidate.path as NSString).standardizingPath
            if fm.fileExists(atPath: candidate.path), seen.insert(key).inserted {
                urls.append(candidate)
            }
        }
        return urls
    }

    private func fileMeta(_ url: URL) -> String {
        guard let values = try? url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) else {
            return "missing"
        }
        let size = values.fileSize ?? 0
        let mtime = values.contentModificationDate?.timeIntervalSince1970 ?? 0
        return "\(size):\(Int64(mtime * 1000))"
    }

    private func firstWorkspacePath(from raw: String) -> String? {
        if let data = raw.data(using: .utf8),
           let array = try? JSONSerialization.jsonObject(with: data) as? [String] {
            for entry in array {
                if let normalized = normalizeWorkspaceURI(entry) {
                    return normalized
                }
            }
        }
        return normalizeWorkspaceURI(raw)
    }

    private func normalizeWorkspaceURI(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.hasPrefix("file://"), let url = URL(string: trimmed) {
            return url.path
        }
        return trimmed
    }

    private func parseDate(_ value: String) -> Date? {
        if let date = isoFractionalFormatter.date(from: value) {
            return date
        }
        return isoBasicFormatter.date(from: value)
    }

    private func int64(_ value: Any?) -> Int64 {
        if let value = value as? Int64 { return value }
        if let value = value as? Int { return Int64(value) }
        if let value = value as? Double { return Int64(value) }
        if let value = value as? String { return Int64(value) ?? 0 }
        return 0
    }

    private func repoInsightKey(for cwd: String) -> String {
        let standardized = (cwd as NSString).standardizingPath
        let components = standardized.split(separator: "/").map(String.init)

        // Map Antigravity worktrees (~/.gemini/antigravity/worktrees/<RepoName>/<branch>) to the repo name
        if let worktreesIndex = components.firstIndex(of: "worktrees"),
           worktreesIndex >= 1,
           components[worktreesIndex - 1].hasPrefix("antigravity"),
           components.count > worktreesIndex + 1 {
            let repoName = components[worktreesIndex + 1]
            let githubCandidate = URL(fileURLWithPath: NSHomeDirectory())
                .appendingPathComponent("Documents/github/\(repoName)").path
            if FileManager.default.fileExists(atPath: githubCandidate) {
                return githubCandidate
            }
            return "/" + components.prefix(worktreesIndex + 2).joined(separator: "/")
        }
        if let githubIndex = components.firstIndex(of: "GitHub"),
           components.count > githubIndex + 1 {
            return "/" + components.prefix(githubIndex + 2).joined(separator: "/")
        }
        if let githubIndex = components.firstIndex(of: "github"),
           components.count > githubIndex + 1 {
            return "/" + components.prefix(githubIndex + 2).joined(separator: "/")
        }
        if standardized == "/Users/kadewu/Documents/Codex"
            || standardized.hasPrefix("/Users/kadewu/Documents/Codex/") {
            return "/Users/kadewu/Documents/Codex"
        }
        return standardized
    }

    private func repoInsightDisplayName(for key: String) -> String {
        let home = NSHomeDirectory()
        if key == "/Users/kadewu/Documents/Codex" {
            return "Codex"
        }
        if key.hasPrefix("/Users/kadewu/Documents/Codex/") {
            return "Codex/" + key.dropFirst("/Users/kadewu/Documents/Codex/".count)
        }
        if key.hasPrefix(home) {
            return "~" + key.dropFirst(home.count)
        }
        return key
    }

    private static func uniqueRootURLs(_ urls: [URL]) -> [URL] {
        var seen = Set<String>()
        var unique: [URL] = []
        for url in urls {
            let standardized = url.standardizedFileURL
            let key = (standardized.path as NSString).standardizingPath
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            unique.append(standardized)
        }
        return unique
    }
}
