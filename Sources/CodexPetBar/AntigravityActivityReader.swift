import Foundation
import SQLite3

/// Read-only recent-session reader for local Antigravity / Gemini conversations.
///
/// Reads `~/.gemini/antigravity/conversation_summaries.db` (and any companion
/// `antigravity-cli` store) for titles, workspaces, parent/subtask hierarchy,
/// and live run status (`CASCADE_RUN_STATUS_RUNNING` / `IDLE`), then enriches
/// recent items from `brain/<id>/.system_generated/logs/transcript.jsonl` for
/// model, turns, token usage, and latest assistant summary. Never writes to any
/// Antigravity files.
final class AntigravityActivityReader {
    private final class TranscriptCacheEntry {
        let fileSize: Int
        let modifiedAt: Date
        let metrics: TranscriptMetrics

        init(fileSize: Int, modifiedAt: Date, metrics: TranscriptMetrics) {
            self.fileSize = fileSize
            self.modifiedAt = modifiedAt
            self.metrics = metrics
        }
    }

    private struct TranscriptMetrics {
        var model: String?
        var turns: Int = 0
        var preview: String?
        var tokens = TokenBreakdown()
    }

    private let explicitRootURLs: [URL]?
    private let activeTimeout: TimeInterval = 20 * 60
    private let staleVisibilityTimeout: TimeInterval = 30 * 60
    private let transcriptCache: NSCache<NSString, TranscriptCacheEntry> = {
        let cache = NSCache<NSString, TranscriptCacheEntry>()
        cache.countLimit = 256
        return cache
    }()

    init(rootURLs: [URL]? = nil) {
        explicitRootURLs = rootURLs
    }

    func read(limit: Int, cutoff: Date) -> [CodexThreadItem] {
        let roots = resolvedRootURLs()
        var byID: [String: CodexThreadItem] = [:]
        for root in roots {
            let dbURL = root.appendingPathComponent("conversation_summaries.db")
            guard FileManager.default.fileExists(atPath: dbURL.path) else { continue }
            for item in readDatabase(at: dbURL, root: root, limit: limit, cutoff: cutoff) {
                if let existing = byID[item.id] {
                    if item.lastActivity > existing.lastActivity {
                        byID[item.id] = item
                    }
                } else {
                    byID[item.id] = item
                }
            }
        }
        return Array(byID.values)
    }

    private func resolvedRootURLs() -> [URL] {
        if let explicitRootURLs {
            return explicitRootURLs
        }
        let home = NSHomeDirectory()
        let candidates = [
            URL(fileURLWithPath: "\(home)/.gemini/antigravity", isDirectory: true),
            URL(fileURLWithPath: "\(home)/.gemini/antigravity-ide", isDirectory: true),
            URL(fileURLWithPath: "\(home)/.gemini/antigravity-cli", isDirectory: true)
        ]
        var seen = Set<String>()
        return candidates.filter { url in
            let path = url.standardizedFileURL.path
            guard seen.insert(path).inserted else { return false }
            return FileManager.default.fileExists(atPath: path)
        }
    }

    private func readDatabase(at dbURL: URL, root: URL, limit: Int, cutoff: Date) -> [CodexThreadItem] {
        var database: OpaquePointer?
        guard sqlite3_open_v2(
            dbURL.path,
            &database,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK, let database else {
            sqlite3_close(database)
            return []
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 250)

        let sql = """
        SELECT conversation_id,
               title,
               preview,
               step_count,
               last_modified_time,
               workspace_uris,
               status,
               parent_conversation_id,
               agent_name,
               not_fully_idle,
               killed,
               last_user_input_time
        FROM conversation_summaries
        ORDER BY last_modified_time DESC
        LIMIT ?
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else {
            return []
        }
        defer { sqlite3_finalize(statement) }
        sqlite3_bind_int(statement, 1, Int32(max(limit * 2, 24)))

        let now = Date()
        var items: [CodexThreadItem] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let rawID = text(statement, 0), !rawID.isEmpty else { continue }
            guard let modifiedText = text(statement, 4),
                  let updatedAt = parseTimestamp(modifiedText),
                  updatedAt >= cutoff else {
                continue
            }

            let rawTitle = text(statement, 1)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rawPreview = text(statement, 2)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let workspaceURIs = text(statement, 5) ?? ""
            let rawStatus = (text(statement, 6) ?? "").uppercased()
            let rawParentID = text(statement, 7)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let rawAgentName = text(statement, 8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let notFullyIdle = integer(statement, 9) != 0
            let killed = integer(statement, 10) != 0
            let lastUserInputAt = text(statement, 11).flatMap(parseTimestamp)

            let transcriptURL = root
                .appendingPathComponent("brain", isDirectory: true)
                .appendingPathComponent(rawID, isDirectory: true)
                .appendingPathComponent(".system_generated", isDirectory: true)
                .appendingPathComponent("logs", isDirectory: true)
                .appendingPathComponent("transcript.jsonl")
            let metrics = loadTranscriptMetrics(at: transcriptURL)

            let titleCandidate = !rawTitle.isEmpty ? rawTitle : rawPreview
            guard let title = cleanTitle(titleCandidate), !title.isEmpty else { continue }

            let isActiveRunning = !killed && (rawStatus.contains("RUNNING") || notFullyIdle)
            let isWaiting = !killed && rawStatus.contains("WAITING")
            let isFresh = now.timeIntervalSince(updatedAt) <= activeTimeout
            let status: ThreadRunStatus
            if isWaiting {
                status = .waiting
            } else if isActiveRunning && isFresh {
                status = .running
            } else if isActiveRunning {
                status = .stale
            } else {
                status = .unread
            }

            let itemID = "antigravity:\(rawID)"
            if status == .stale,
               !TaskBarSettings.isPinned(itemID),
               now.timeIntervalSince(updatedAt) > staleVisibilityTimeout {
                continue
            }

            let previewCandidate = metrics.preview ?? (rawPreview != rawTitle ? rawPreview : nil)
            let preview = compactPreview(previewCandidate)
            let parentID = rawParentID.isEmpty ? nil : "antigravity:\(rawParentID)"
            let cwd = firstWorkspacePath(from: workspaceURIs)
            let startedAt: Date? = status == .running ? (lastUserInputAt ?? updatedAt) : nil

            items.append(CodexThreadItem(
                id: itemID,
                title: title,
                preview: preview,
                cwd: cwd,
                lastActivity: updatedAt,
                startedAt: startedAt,
                externalReadAt: nil,
                status: status,
                turns: max(metrics.turns, 1),
                compressionCount: nil,
                source: "antigravity",
                isExplicitUnread: false,
                codexUpdatedAt: nil,
                tokensUsed: metrics.tokens.displayTotal,
                tokenBreakdown: metrics.tokens,
                model: metrics.model,
                threadKind: parentID == nil ? .root : .subtask,
                parentThreadID: parentID,
                agentNickname: rawAgentName.isEmpty ? nil : rawAgentName,
                agentPath: nil,
                plan: nil,
                launchTarget: .codexDesktop
            ))
            if items.count >= limit {
                break
            }
        }
        return items
    }

    private func loadTranscriptMetrics(at url: URL) -> TranscriptMetrics {
        let keys: Set<URLResourceKey> = [.fileSizeKey, .contentModificationDateKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let fileSize = values.fileSize,
              fileSize > 0 else {
            return TranscriptMetrics()
        }
        let modifiedAt = values.contentModificationDate ?? .distantPast
        let cacheKey = url.standardizedFileURL.path as NSString
        if let cached = transcriptCache.object(forKey: cacheKey),
           cached.fileSize == fileSize,
           cached.modifiedAt == modifiedAt {
            return cached.metrics
        }

        var metrics = TranscriptMetrics()
        guard let data = try? Data(contentsOf: url, options: [.mappedIfSafe]),
              let content = String(data: data, encoding: .utf8) else {
            return metrics
        }
        for line in content.split(separator: "\n", omittingEmptySubsequences: true) {
            guard let lineData = String(line).data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: lineData) as? [String: Any] else {
                continue
            }
            if let model = (object["model"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !model.isEmpty {
                metrics.model = model
            }
            let type = (object["type"] as? String) ?? ""
            if type == "USER_INPUT" {
                metrics.turns += 1
            } else if type == "PLANNER_RESPONSE" {
                if let reply = extractAssistantReply(from: object) {
                    metrics.preview = reply
                }
            }
            let freshInput = intValue(object["input_tokens"])
            let cachedInput = intValue(object["cache_read_tokens"])
            let output = intValue(object["output_tokens"])
            let reasoning = intValue(object["thought_tokens"] ?? object["thinking_tokens"])
            let totalInput = freshInput + cachedInput
            let total = totalInput + output
            if total > 0 {
                metrics.tokens.input += totalInput
                metrics.tokens.cachedInput += cachedInput
                metrics.tokens.output += output
                metrics.tokens.reasoningOutput += reasoning
                metrics.tokens.total += total
                metrics.tokens.hasDetailedCounters = true
            }
        }
        transcriptCache.setObject(
            TranscriptCacheEntry(fileSize: fileSize, modifiedAt: modifiedAt, metrics: metrics),
            forKey: cacheKey
        )
        return metrics
    }

    private func extractAssistantReply(from object: [String: Any]) -> String? {
        for key in ["response", "content", "text", "message"] {
            if let text = object[key] as? String {
                let cleaned = stripMarkdownForPreview(text)
                if !cleaned.isEmpty {
                    return cleaned
                }
            }
        }
        return nil
    }

    private func firstWorkspacePath(from rawJSON: String) -> String? {
        let trimmed = rawJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let data = trimmed.data(using: .utf8),
              let uris = try? JSONSerialization.jsonObject(with: data) as? [String],
              let first = uris.first, !first.isEmpty else {
            return nil
        }
        if first.hasPrefix("file://"), let url = URL(string: first) {
            return url.path
        }
        return first
    }

    private func parseTimestamp(_ value: String) -> Date? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized = trimmed.replacingOccurrences(of: " ", with: "T")
        let isoFractional = ISO8601DateFormatter()
        isoFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFractional.date(from: normalized) {
            return date
        }
        let isoBasic = ISO8601DateFormatter()
        isoBasic.formatOptions = [.withInternetDateTime]
        if let date = isoBasic.date(from: normalized) {
            return date
        }
        return nil
    }

    private func compactPreview(_ value: String?) -> String? {
        guard let value else { return nil }
        let cleaned = stripMarkdownForPreview(value)
        guard !cleaned.isEmpty else { return nil }
        return cleaned.count > 260 ? String(cleaned.prefix(260)) + "…" : cleaned
    }

    private func text(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard let value = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: value)
    }

    private func integer(_ statement: OpaquePointer, _ index: Int32) -> Int {
        sqlite3_column_type(statement, index) == SQLITE_NULL ? 0 : Int(sqlite3_column_int64(statement, index))
    }

    private func intValue(_ value: Any?) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? Int64 { return Int(value) }
        if let value = value as? Double { return Int(value) }
        if let value = value as? String { return Int(value) ?? 0 }
        return 0
    }
}
