import Cocoa
import Foundation

private let shortFolderNameCache: NSCache<NSString, NSString> = {
    let cache = NSCache<NSString, NSString>()
    cache.countLimit = 1024
    return cache
}()

enum TaskBarLocale {
    static var isChinese: Bool {
        for suite in ["local.ai-token-meter", "local.codex-token-meter"] {
            if let shared = UserDefaults(suiteName: suite)?.string(forKey: "appLanguage") {
                let lowered = shared.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if lowered.hasPrefix("zh") || lowered == "chinese" || lowered == "traditionalchinese" {
                    return true
                }
                if !lowered.isEmpty {
                    return false
                }
            }
        }
        return Locale.preferredLanguages.first?.lowercased().hasPrefix("zh") ?? true
    }
}

/// Strip raw Markdown formatting markers from assistant summaries so Task Bar
/// rows read like crisp plain-text previews instead of raw `**bold**` / `` `code` ``.
func stripMarkdownForPreview(_ raw: String) -> String {
    var text = raw
        .replacingOccurrences(of: "\r\n", with: "\n")
        .replacingOccurrences(of: "\r", with: "\n")

    // Remove fenced code block delimiters while keeping inner text readable.
    text = text.replacingOccurrences(of: #"```[a-zA-Z0-9_+-]*\n?"#, with: " ", options: .regularExpression)
    text = text.replacingOccurrences(of: "```", with: " ")

    // Convert Markdown links `[label](url)` -> `label`.
    text = text.replacingOccurrences(of: #"\[([^\]]+)\]\([^\)]+\)"#, with: "$1", options: .regularExpression)

    // Strip leading heading / blockquote / bullet markers per line.
    let cleanedLines = text
        .split(separator: "\n", omittingEmptySubsequences: true)
        .map { line -> String in
            var s = String(line).trimmingCharacters(in: .whitespaces)
            s = s.replacingOccurrences(of: #"^#{1,6}\s+"#, with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: #"^>\s*"#, with: "", options: .regularExpression)
            s = s.replacingOccurrences(of: #"^[-*+]\s+"#, with: "", options: .regularExpression)
            return s
        }
        .filter { !$0.isEmpty }
    text = cleanedLines.joined(separator: " ")

    // Strip standalone Markdown horizontal rules.
    text = text.replacingOccurrences(of: #"(?m)^\s*([-*_])\1{2,}\s*$"#, with: " ", options: .regularExpression)
    text = text.replacingOccurrences(of: #"\s+---+\s+"#, with: " ", options: .regularExpression)

    // Strip inline emphasis and code ticks.
    text = text.replacingOccurrences(of: #"\*\*([^*]+)\*\*"#, with: "$1", options: .regularExpression)
    text = text.replacingOccurrences(of: #"__([^_]+)__"#, with: "$1", options: .regularExpression)
    text = text.replacingOccurrences(of: #"`([^`]+)`"#, with: "$1", options: .regularExpression)
    text = text.replacingOccurrences(of: "~~", with: "")
    text = text.replacingOccurrences(of: "**", with: "")
    text = text.replacingOccurrences(of: "__", with: "")
    text = text.replacingOccurrences(of: "`", with: "")

    // Collapse repeated whitespace.
    text = text.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    return text.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func summaryText(runningCount: Int, waitingCount: Int, unreadCount: Int) -> String {
    let zh = TaskBarLocale.isChinese
    if runningCount == 0 && waitingCount == 0 && unreadCount == 0 {
        return zh ? "全部已处理" : "All caught up"
    }
    var parts: [String] = []
    if runningCount > 0 {
        parts.append(zh ? "\(runningCount) 运行中" : "\(runningCount) running")
    }
    if waitingCount > 0 {
        parts.append(zh ? "\(waitingCount) 待输入" : "\(waitingCount) waiting")
    }
    if unreadCount > 0 {
        parts.append(zh ? "\(unreadCount) 已完成" : "\(unreadCount) done")
    }
    return parts.joined(separator: " · ")
}

func statusColor(_ status: ThreadRunStatus) -> NSColor {
    switch status {
    case .running:
        return NSColor(calibratedRed: 0.20, green: 0.83, blue: 0.60, alpha: 1)
    case .stale:
        return NSColor(calibratedWhite: 0.58, alpha: 1)
    case .waiting:
        return NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.14, alpha: 1)
    case .unread:
        return NSColor(calibratedRed: 0.38, green: 0.65, blue: 0.98, alpha: 1)
    }
}

func compactStatusLabel(_ status: ThreadRunStatus) -> String {
    switch status {
    case .running:
        return "RUN"
    case .stale:
        return "IDLE"
    case .waiting:
        return "WAIT"
    case .unread:
        return "UNREAD"
    }
}

/// Crisp jewel-tone status colors aligned with AI Token Meter's dark slate UI.
func statusAccentColor(_ status: ThreadRunStatus) -> NSColor {
    switch status {
    case .running:
        return NSColor(calibratedRed: 0.20, green: 0.83, blue: 0.60, alpha: 1)
    case .stale:
        return NSColor(calibratedWhite: 0.58, alpha: 1)
    case .waiting:
        return NSColor(calibratedRed: 0.98, green: 0.75, blue: 0.14, alpha: 1)
    case .unread:
        return NSColor(calibratedRed: 0.38, green: 0.65, blue: 0.98, alpha: 1)
    }
}

func rowStatusLabel(_ status: ThreadRunStatus) -> String {
    if TaskBarLocale.isChinese {
        switch status {
        case .running: return "运行中"
        case .stale: return "无活动"
        case .waiting: return "待输入"
        case .unread: return "已完成"
        }
    }
    switch status {
    case .running: return "Running"
    case .stale: return "Inactive"
    case .waiting: return "Waiting"
    case .unread: return "Done"
    }
}

/// Metadata trailing text: colored status word, optionally followed by the
/// Codex / Claude source label in its accent color.
func rowMetadataAttributed(for item: CodexThreadItem, showSource: Bool) -> NSAttributedString {
    let font = NSFont.systemFont(ofSize: 10.5, weight: .medium)
    let result = NSMutableAttributedString(string: rowStatusLabel(item.status), attributes: [
        .font: font,
        .foregroundColor: statusAccentColor(item.status)
    ])
    if showSource {
        result.append(NSAttributedString(string: "   ·  ", attributes: [
            .font: font,
            .foregroundColor: NSColor(calibratedWhite: 0.42, alpha: 1)
        ]))
        result.append(NSAttributedString(string: sourceLabel(item), attributes: [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
            .foregroundColor: sourceColor(item)
        ]))
    }
    return result
}

/// Just the colored status word — used for the compact layout's left rail,
/// where the source label lives on its own line.
func rowStatusOnlyAttributed(for item: CodexThreadItem) -> NSAttributedString {
    NSAttributedString(string: rowStatusLabel(item.status), attributes: [
        .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
        .foregroundColor: statusAccentColor(item.status)
    ])
}

/// Just the colored Codex / Claude source label, for the compact left rail.
func rowSourceAttributed(for item: CodexThreadItem) -> NSAttributedString {
    NSAttributedString(string: sourceLabel(item), attributes: [
        .font: NSFont.systemFont(ofSize: 10.5, weight: .semibold),
        .foregroundColor: sourceColor(item)
    ])
}

/// Clock-style elapsed time: "MM:SS", or "HH:MM:SS" once past an hour.
func clockDuration(_ date: Date) -> String {
    let total = max(0, Int(Date().timeIntervalSince(date)))
    let hours = total / 3600
    let minutes = (total % 3600) / 60
    let seconds = total % 60
    if hours > 0 {
        return String(format: "%02d:%02d:%02d", hours, minutes, seconds)
    }
    return String(format: "%02d:%02d", minutes, seconds)
}

func statusRank(_ status: ThreadRunStatus) -> Int {
    switch status {
    case .stale: return 0
    case .running: return 1
    case .waiting: return 2
    case .unread: return 3
    }
}

func statusDisplayRank(_ status: ThreadRunStatus) -> Int {
    let order = TaskBarSettings.statusGroupOrder
    let base = (order.firstIndex(of: TaskStatusGroup.group(for: status)) ?? 0) * 10
    return base
}

func stableThreadOrder(_ lhs: CodexThreadItem, _ rhs: CodexThreadItem) -> Bool {
    // Pinned threads float above everything; among themselves they keep the
    // same status/user-selected ordering as the rest of the list.
    let pinned = TaskBarSettings.pinnedThreadIDs
    let lhsPinned = pinned.contains(lhs.id)
    let rhsPinned = pinned.contains(rhs.id)
    if lhsPinned != rhsPinned { return lhsPinned }

    let lhsRank = statusDisplayRank(lhs.status)
    let rhsRank = statusDisplayRank(rhs.status)
    if lhsRank != rhsRank { return lhsRank < rhsRank }

    let sortMode = TaskBarSettings.threadSortMode
    if sortMode == .manual {
        let lhsManualRank = TaskBarSettings.manualThreadRank(lhs.id)
        let rhsManualRank = TaskBarSettings.manualThreadRank(rhs.id)
        if lhsManualRank != rhsManualRank {
            switch (lhsManualRank, rhsManualRank) {
            case let (lhsRank?, rhsRank?): return lhsRank < rhsRank
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none): break
            }
        }
    }
    let lhsPrimary = threadSortTimestamp(lhs, mode: sortMode)
    let rhsPrimary = threadSortTimestamp(rhs, mode: sortMode)
    if lhsPrimary != rhsPrimary {
        return sortMode.sortsAscending ? lhsPrimary < rhsPrimary : lhsPrimary > rhsPrimary
    }

    let lhsActivity = lhs.lastActivity.timeIntervalSince1970
    let rhsActivity = rhs.lastActivity.timeIntervalSince1970
    if lhsActivity != rhsActivity { return lhsActivity > rhsActivity }

    let lhsID = lhs.id.lowercased()
    let rhsID = rhs.id.lowercased()
    if lhsID != rhsID { return lhsID > rhsID }

    return lhs.title.localizedCaseInsensitiveCompare(rhs.title) == .orderedAscending
}

private func threadSortTimestamp(_ item: CodexThreadItem, mode: TaskThreadSortMode) -> TimeInterval {
    switch mode {
    case .updatedNewest:
        return item.lastActivity.timeIntervalSince1970
    case .startedNewest, .startedOldest:
        return (item.startedAt ?? item.lastActivity).timeIntervalSince1970
    case .manual:
        return item.lastActivity.timeIntervalSince1970
    }
}

extension Array where Element == CodexThreadItem {
    var primaryThreads: [CodexThreadItem] {
        filter { !$0.isSubtask && !$0.isInternalApprovalThread }
    }

    func subtasks(parentID: String) -> [CodexThreadItem] {
        let parent = first { !$0.isSubtask && $0.id == parentID }
        return filter {
            $0.isSubtask
                && !$0.isInternalApprovalThread
                && $0.parentThreadID == parentID
                && isSubtaskFromCurrentRun($0, parent: parent)
        }
            .sorted { lhs, rhs in
                let rank: (ThreadRunStatus) -> Int = { status in
                    switch status {
                    case .running: return 0
                    case .waiting: return 1
                    case .unread: return 2
                    case .stale: return 3
                    }
                }
                let lhsRank = rank(lhs.status)
                let rhsRank = rank(rhs.status)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                return lhs.lastActivity > rhs.lastActivity
            }
    }

    func limitedForTaskBar(limit: Int) -> [CodexThreadItem] {
        let limit = Swift.max(1, limit)
        // Subtasks are children of a primary row and never consume the primary-thread
        // limit. Keep them only when their parent is retained so they cannot leak back
        // into the top-level list as standalone rows.
        let roots = primaryThreads
        let pinned = TaskBarSettings.pinnedThreadIDs
        let alwaysKeptCount = roots.filter { $0.status != .unread || pinned.contains($0.id) }.count
        let doneAllowed = Swift.max(0, limit - alwaysKeptCount)
        var doneKept = 0
        let retainedRoots = roots.filter { item in
            guard item.status == .unread, !pinned.contains(item.id) else { return true }
            defer { doneKept += 1 }
            return doneKept < doneAllowed
        }
        let retainedRootIDs = Set(retainedRoots.map(\.id))
        return filter { item in
            if item.isSubtask {
                guard !item.isInternalApprovalThread else { return false }
                guard let parentID = item.parentThreadID else { return false }
                guard retainedRootIDs.contains(parentID) else { return false }
                let parent = retainedRoots.first { $0.id == parentID }
                return isSubtaskFromCurrentRun(item, parent: parent)
            }
            return retainedRootIDs.contains(item.id)
        }
    }
}

/// A Codex thread can be resumed days after its earlier subagents completed.
/// The state database keeps those child threads attached to the same parent,
/// but Task Bar should describe the parent's current run rather than its full
/// lifetime history.
private func isSubtaskFromCurrentRun(_ item: CodexThreadItem, parent: CodexThreadItem?) -> Bool {
    guard item.status == .unread,
          let parent,
          parent.status != .unread,
          let currentRunStartedAt = parent.startedAt else {
        return true
    }
    // Allow a small timestamp tolerance because rollout and state-database
    // timestamps can be written independently around the spawn boundary.
    return item.lastActivity.timeIntervalSince(currentRunStartedAt) >= -2
}

func statusLabel(_ status: ThreadRunStatus) -> String {
    switch status {
    case .running: return "Running"
    case .stale: return "Stopped"
    case .waiting: return "Waiting"
    case .unread: return "Unread"
    }
}

func detailText(for item: CodexThreadItem) -> String {
    let folder = item.cwd.flatMap { cwd -> String? in
        guard !cwd.isEmpty else { return nil }
        return shortFolderName(cwd)
    }
    if item.status == .running || item.status == .stale {
        return folder ?? relative(item.lastActivity)
    }
    return [folder, relative(item.lastActivity)]
        .compactMap { $0 }
        .joined(separator: "  ·  ")
}

func statusElapsedText(for item: CodexThreadItem) -> String? {
    switch item.status {
    case .running, .stale:
        return clockDuration(item.startedAt ?? item.lastActivity)
    case .waiting:
        return clockDuration(item.lastActivity)
    case .unread:
        return clockDuration(item.lastActivity)
    }
}

func tooltipText(for item: CodexThreadItem) -> String {
    tooltipRows(for: item)
        .filter { !$0.isSeparator }
        .map { "\($0.label): \($0.value)" }
        .joined(separator: "\n")
}

func tooltipRows(for item: CodexThreadItem) -> [ThreadTooltipRow] {
    let hiddenItems = TaskBarSettings.hoverHiddenItemIDs
    var rows: [ThreadTooltipRow] = []
    for layoutItem in TaskBarSettings.hoverLayout {
        guard !hiddenItems.contains(layoutItem.visibilityKey) else { continue }
        switch layoutItem {
        case .separator:
            rows.append(.separator())
        case .field(let field):
            guard let row = tooltipRow(for: field, item: item) else { continue }
            rows.append(row)
        }
    }
    return cleanedTooltipRows(rows)
}

func tooltipRow(for field: TaskHoverField, item: CodexThreadItem) -> ThreadTooltipRow? {
    switch field {
    case .status:
        return ThreadTooltipRow("状态", tooltipStatusLabel(item.status), valueColor: statusColor(item.status), emphasized: true)
    case .folder:
        guard let cwd = item.cwd, !cwd.isEmpty else { return nil }
        return ThreadTooltipRow("项目", shortFolderName(cwd))
    case .branch:
        guard let branch = gitBranchName(for: item.cwd), !branch.isEmpty else { return nil }
        return ThreadTooltipRow("分支", branch)
    case .worktree:
        guard let worktree = worktreeName(for: item.cwd), !worktree.isEmpty else { return nil }
        return ThreadTooltipRow("Worktree", worktree)
    case .input:
        guard item.tokenBreakdown.hasDetailedCounters else { return nil }
        return ThreadTooltipRow("输入", compactTokenCount(item.tokenBreakdown.input))
    case .output:
        guard item.tokenBreakdown.hasDetailedCounters else { return nil }
        return ThreadTooltipRow("输出", compactTokenCount(item.tokenBreakdown.output))
    case .cacheRate:
        guard item.tokenBreakdown.hasDetailedCounters,
              let cacheRate = cacheRateText(for: item.tokenBreakdown) else { return nil }
        return ThreadTooltipRow("缓存率", cacheRate)
    case .tokenTotal:
        guard !item.tokenBreakdown.hasDetailedCounters,
              let total = item.tokenBreakdown.displayTotal else { return nil }
        return ThreadTooltipRow("Token 消耗", compactTokenCount(total))
    case .cost:
        guard let value = TaskCostEstimator.usdValue(for: item) else { return nil }
        return ThreadTooltipRow("API 等价成本", TaskCostEstimator.displayUSD(value))
    case .turns:
        guard item.turns > 0 else { return nil }
        return ThreadTooltipRow("对话轮次", "\(item.turns)")
    case .compression:
        guard let compressionCount = item.compressionCount else { return nil }
        return ThreadTooltipRow("压缩次数", "\(compressionCount)")
    case .model:
        guard let model = item.model, !model.isEmpty else { return nil }
        return ThreadTooltipRow("模型", tooltipModelName(model))
    }
}

func tooltipModelName(_ model: String) -> String {
    let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
    let lowered = trimmed.lowercased()
    if lowered.hasPrefix("gemini-") {
        let stripped = lowered
            .replacingOccurrences(of: #"-tiered-(xhigh|high|medium|low)$"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"-(xhigh|high|medium|low)$"#, with: "", options: .regularExpression)
        let parts = stripped.split(separator: "-")
        if parts.count >= 3 {
            let suffix = parts.dropFirst(2).map(\.capitalized).joined(separator: " ")
            return "Gemini \(parts[1]) \(suffix)"
        }
    }
    let parts = lowered.split(separator: "-", omittingEmptySubsequences: false)
    if parts.count >= 3,
       parts[0] == "claude",
       ["opus", "sonnet", "haiku", "fable", "mythos"].contains(parts[1]),
       !parts[2].isEmpty, parts[2].allSatisfy(\.isNumber) {
        let minor = parts.count > 3 && !parts[3].isEmpty && parts[3].allSatisfy(\.isNumber)
            ? ".\(parts[3])" : ""
        return "\(parts[1].capitalized) \(parts[2])\(minor)"
    }
    if parts.count >= 3,
       parts[0] == "gpt",
       parts[1].first?.isNumber == true,
       parts[1].allSatisfy({ $0.isNumber || $0.isLetter || $0 == "." }),
       parts.dropFirst(2).allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isLetter) }) {
        return "GPT \(parts[1]) \(parts.dropFirst(2).map(\.capitalized).joined(separator: " "))"
    }
    return trimmed
}

func cleanedTooltipRows(_ rows: [ThreadTooltipRow]) -> [ThreadTooltipRow] {
    var result: [ThreadTooltipRow] = []
    for row in rows {
        if row.isSeparator {
            guard !result.isEmpty, result.last?.isSeparator != true else { continue }
        }
        result.append(row)
    }
    while result.last?.isSeparator == true {
        result.removeLast()
    }
    return result
}

func tooltipStatusLabel(_ status: ThreadRunStatus) -> String {
    switch status {
    case .running: return "运行中"
    case .stale: return "无活动（未确认停止）"
    case .waiting: return "等待输入"
    case .unread: return "未读"
    }
}

var menuPanelWidth: CGFloat { TaskBarBuild.isClassicPage ? 444 : 464 }
let taskBarPopoverMinWidth: CGFloat = 360
let taskBarPopoverMinHeight: CGFloat = 200
let taskBarVisibleThreadLimit = 12
let taskBarCandidateThreadLimit = 48
// Shared slate dark palette aligned with AI Token Meter and modern macOS command surfaces.
var menuPanelBackground: NSColor {
    TaskBarBuild.isClassicPage
        ? NSColor(calibratedRed: 0.071, green: 0.086, blue: 0.114, alpha: 0.985)
        : NSColor(calibratedRed: 0.055, green: 0.068, blue: 0.092, alpha: 0.985)
}
let taskBarPanelBorder = NSColor(calibratedWhite: 1.0, alpha: 0.11)
let taskBarCardBackground = NSColor(calibratedRed: 0.102, green: 0.125, blue: 0.172, alpha: 0.95)
let taskBarCardHover = NSColor(calibratedRed: 0.137, green: 0.168, blue: 0.228, alpha: 0.98)
let taskBarCardBorder = NSColor(calibratedWhite: 1.0, alpha: 0.075)
let taskBarCardHoverBorder = NSColor(calibratedWhite: 1.0, alpha: 0.16)
let taskBarSegmentBackground = NSColor(calibratedRed: 0.086, green: 0.106, blue: 0.145, alpha: 0.98)
let taskBarSegmentActive = NSColor(calibratedRed: 0.165, green: 0.204, blue: 0.282, alpha: 1.0)
let taskBarWarmAccent = NSColor(calibratedRed: 0.36, green: 0.56, blue: 0.98, alpha: 1.0)
var taskBarRowHeight: CGFloat { 102 }
let taskBarCompactRowHeight: CGFloat = 80
let taskBarEmptyStateHeight: CGFloat = 112

/// The experimental Island surface uses a denser, continuous activity stream.
/// Keep the stable Task Bar's configurable row sizing unchanged.
func taskBarDisplayedRowHeight(for layout: TaskRowLayoutStyle) -> CGFloat {
    TaskBarBuild.isBeta ? 52 : layout.rowHeight
}

func taskBarPopoverMaxHeight() -> CGFloat {
    let mouse = NSEvent.mouseLocation
    let screenHeight = NSScreen.screens.first { $0.frame.contains(mouse) }?.visibleFrame.height
        ?? NSScreen.main?.visibleFrame.height
        ?? 900
    return min(620, max(360, screenHeight - 110))
}

func taskBarPopoverMaxResizableSize() -> NSSize {
    let mouse = NSEvent.mouseLocation
    let visibleFrame = NSScreen.screens.first { $0.frame.contains(mouse) }?.visibleFrame
        ?? NSScreen.main?.visibleFrame
        ?? NSRect(x: 0, y: 0, width: 900, height: 900)
    return NSSize(
        width: max(taskBarPopoverMinWidth, min(760, visibleFrame.width - 48)),
        height: max(taskBarPopoverMinHeight, visibleFrame.height - 110)
    )
}

func isReadDismissible(_ status: ThreadRunStatus) -> Bool {
    switch status {
    case .waiting, .unread:
        return true
    case .running, .stale:
        return false
    }
}

func isClaudeThread(_ item: CodexThreadItem) -> Bool {
    item.source == "claude-code"
        || item.source == "claude-home"
        || item.id.hasPrefix("claude:")
        || item.id.hasPrefix("claude-home:")
}

func isCodexAPIThread(_ item: CodexThreadItem) -> Bool {
    item.source.contains("codex-api")
}

func codexThreadKind(_ raw: String?) -> CodexThreadKind {
    switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "subagent", "subtask": return .subtask
    case "automation": return .automation
    case "guardian_review": return .internalApproval
    default: return .root
    }
}

func codexThreadLaunchTarget(source _: String?, historyMode _: String? = nil) -> TaskLaunchTarget {
    // `vscode` in Codex's local state database describes an internal client
    // hint. These task IDs belong to Codex Desktop, which is the only target
    // Task Bar should use when a user opens a Codex task. Current Codex builds
    // accept paginated task IDs through their registered thread route as well,
    // so preserving the ID is what lets the app select the requested task.
    return .codexDesktop
}

func isVSCodeThread(_ item: CodexThreadItem) -> Bool {
    item.launchTarget == .visualStudioCode
}

func isOpenCodeThread(_ item: CodexThreadItem) -> Bool {
    item.source == "opencode"
        || item.id.hasPrefix("opencode:")
}

func isAntigravityThread(_ item: CodexThreadItem) -> Bool {
    item.source == "antigravity"
        || item.id.hasPrefix("antigravity:")
}

func sourceLabel(_ item: CodexThreadItem) -> String {
    if isClaudeThread(item) {
        return "Claude"
    }
    if isAntigravityThread(item) {
        return "Gemini"
    }
    if isVSCodeThread(item) {
        // `vscode` is a Codex state-store launch hint, not a separate AI
        // product. Present the conversation as Codex while retaining that hint
        // internally so opening older threads continues to use the compatible
        // client.
        return "Codex"
    }
    if isCodexAPIThread(item) {
        return "Codex API"
    }
    if isOpenCodeThread(item) {
        return "OpenCode"
    }
    return "Codex"
}

func sourceColor(_ item: CodexThreadItem) -> NSColor {
    if isClaudeThread(item) {
        return NSColor(calibratedRed: 0.91, green: 0.48, blue: 0.28, alpha: 1)
    }
    if isAntigravityThread(item) {
        return NSColor(calibratedRed: 0.18, green: 0.83, blue: 0.75, alpha: 1)
    }
    if isVSCodeThread(item) {
        return NSColor(calibratedRed: 0.45, green: 0.58, blue: 1.0, alpha: 1)
    }
    if isCodexAPIThread(item) {
        return NSColor(calibratedRed: 0.36, green: 0.78, blue: 0.88, alpha: 1)
    }
    if isOpenCodeThread(item) {
        return NSColor(calibratedRed: 0.68, green: 0.52, blue: 1.0, alpha: 1)
    }
    return NSColor(calibratedRed: 0.45, green: 0.58, blue: 1.0, alpha: 1)
}

func gitBranchName(for cwd: String?) -> String? {
    guard let cwd, !cwd.isEmpty else { return nil }
    let fileManager = FileManager.default
    let folderURL = URL(fileURLWithPath: cwd, isDirectory: true)
    let dotGitURL = folderURL.appendingPathComponent(".git")
    var isDirectory: ObjCBool = false
    var gitDirectoryURL: URL

    if fileManager.fileExists(atPath: dotGitURL.path, isDirectory: &isDirectory), isDirectory.boolValue {
        gitDirectoryURL = dotGitURL
    } else if let gitFile = try? String(contentsOf: dotGitURL, encoding: .utf8),
              let gitdirLine = gitFile.split(separator: "\n").first(where: { $0.lowercased().hasPrefix("gitdir:") }) {
        let path = gitdirLine.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines)
        gitDirectoryURL = path.hasPrefix("/")
            ? URL(fileURLWithPath: path, isDirectory: true)
            : folderURL.appendingPathComponent(path, isDirectory: true).standardizedFileURL
    } else {
        return nil
    }

    guard let head = try? String(contentsOf: gitDirectoryURL.appendingPathComponent("HEAD"), encoding: .utf8)
        .trimmingCharacters(in: .whitespacesAndNewlines),
          !head.isEmpty else {
        return nil
    }
    if head.hasPrefix("ref: refs/heads/") {
        return String(head.dropFirst("ref: refs/heads/".count))
    }
    if head.count >= 7 {
        return String(head.prefix(7))
    }
    return head
}

func worktreeName(for cwd: String?) -> String? {
    guard let cwd, !cwd.isEmpty else { return nil }
    let normalized = URL(fileURLWithPath: cwd, isDirectory: true).standardizedFileURL.path
    let components = normalized.split(separator: "/").map(String.init)
    if let worktreesIndex = components.firstIndex(of: ".codex"),
       components.indices.contains(worktreesIndex + 2),
       components[worktreesIndex + 1] == "worktrees" {
        let id = components[worktreesIndex + 2]
        let folder = components.last ?? id
        return id == folder ? id : "\(id) / \(folder)"
    }

    let dotGitURL = URL(fileURLWithPath: normalized, isDirectory: true).appendingPathComponent(".git")
    guard let gitFile = try? String(contentsOf: dotGitURL, encoding: .utf8),
          let gitdirLine = gitFile.split(separator: "\n").first(where: { $0.lowercased().hasPrefix("gitdir:") }) else {
        return nil
    }
    let gitdir = String(gitdirLine.dropFirst("gitdir:".count)).trimmingCharacters(in: .whitespacesAndNewlines)
    let gitComponents = gitdir.split(separator: "/").map(String.init)
    guard let index = gitComponents.lastIndex(of: "worktrees"),
          gitComponents.indices.contains(index + 1) else {
        return nil
    }
    return gitComponents[index + 1]
}

func mergedCompressionCount(_ existing: Int?, _ candidate: Int) -> Int? {
    guard let existing else { return candidate }
    return max(existing, candidate)
}

func cleanTitle(_ value: String?) -> String? {
    guard let value else { return nil }
    let compact = normalizedTitleText(value)
    guard !compact.isEmpty else { return nil }
    guard !isUninformativeTitle(compact) else { return nil }
    if compact.count <= 68 {
        return compact
    }
    return String(compact.prefix(65)) + "..."
}

func cleanTitleCandidate(_ values: String?...) -> String? {
    for value in values {
        if let title = cleanTitle(value) {
            return title
        }
    }
    return nil
}

func normalizedTitleText(_ value: String) -> String {
    let withoutMarkup = removingBareURLs(
        from: replacingMarkdownLinksWithLabels(
            in: removingMediaMarkup(
                from: removingPluginMarkdownLinks(from: value)
            )
        )
    )
    return withoutMarkup
        .replacingOccurrences(of: "\n", with: " ")
        .replacingOccurrences(of: "\t", with: " ")
        .replacingOccurrences(of: "`", with: "")
        .replacingOccurrences(of: "[", with: " ")
        .replacingOccurrences(of: "]", with: " ")
        .replacingOccurrences(of: "(", with: " ")
        .replacingOccurrences(of: ")", with: " ")
        .split(separator: " ")
        .joined(separator: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func isUninformativeTitle(_ value: String) -> Bool {
    let lower = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !lower.isEmpty else { return true }
    if lower.hasPrefix("http://")
        || lower.hasPrefix("https://")
        || lower.hasPrefix("www.")
        || lower.hasPrefix("plugin://")
        || lower.hasPrefix("file://")
        || lower.hasPrefix("/var/folders/")
        || lower.hasPrefix("/tmp/")
        || lower.hasPrefix("<image")
        || lower.hasPrefix("image name=")
        || lower.hasPrefix("# files mentioned")
        || lower == "image"
        || lower == "unknown" {
        return true
    }
    if lower.contains("<image")
        || lower.contains("</image>")
        || lower.contains("codex-clipboard-")
        || lower.contains("automation_id")
        || lower.contains("<heartbeat") {
        return true
    }
    let punctuation = CharacterSet(charactersIn: "[](){}<>`'\"·,.;:：/\\|-_ ")
    let stripped = lower.trimmingCharacters(in: punctuation)
    if stripped.isEmpty { return true }
    if looksLikeURLHost(stripped) { return true }
    return false
}

func removingMediaMarkup(from value: String) -> String {
    var result = value
    result = result.replacingOccurrences(
        of: #"!\[[^\]]*\]\([^\)]*\)"#,
        with: " ",
        options: .regularExpression
    )
    result = result.replacingOccurrences(
        of: #"<image\b[^>]*>.*?</image>"#,
        with: " ",
        options: [.regularExpression, .caseInsensitive]
    )
    result = result.replacingOccurrences(
        of: #"<image\b[^>]*>"#,
        with: " ",
        options: [.regularExpression, .caseInsensitive]
    )
    return result
}

func replacingMarkdownLinksWithLabels(in value: String) -> String {
    var result = ""
    var index = value.startIndex

    while index < value.endIndex {
        if value[index] == "[",
           let closeBracket = value[index...].firstIndex(of: "]") {
            let openParen = value.index(after: closeBracket)
            if openParen < value.endIndex,
               value[openParen] == "(",
               let closeParen = value[openParen...].firstIndex(of: ")") {
                let label = String(value[value.index(after: index)..<closeBracket])
                if !isUninformativeLinkLabel(label) {
                    result.append(label)
                }
                result.append(" ")
                index = value.index(after: closeParen)
                continue
            }
        }

        result.append(value[index])
        index = value.index(after: index)
    }

    return result
}

func removingBareURLs(from value: String) -> String {
    value
        .replacingOccurrences(
            of: #"(?i)\b(?:https?://|www\.)\S+"#,
            with: " ",
            options: .regularExpression
        )
        .replacingOccurrences(
            of: #"(?i)\b[a-z0-9.-]+\.(?:com|net|org|io|ai|cn|co|dev|app|site|xyz)(?:/\S*)?"#,
            with: " ",
            options: .regularExpression
        )
}

func isUninformativeLinkLabel(_ value: String) -> Bool {
    let compact = value.trimmingCharacters(in: .whitespacesAndNewlines)
    if compact.isEmpty { return true }
    let lower = compact.lowercased()
    return lower.hasPrefix("http://")
        || lower.hasPrefix("https://")
        || lower.hasPrefix("www.")
        || looksLikeURLHost(lower)
}

func looksLikeURLHost(_ value: String) -> Bool {
    guard value.contains(".") else { return false }
    let lower = value.lowercased()
    let hostSuffixes = [".com", ".net", ".org", ".io", ".ai", ".cn", ".co", ".dev", ".app", ".site", ".xyz"]
    return hostSuffixes.contains { suffix in
        lower == String(lower.prefix(max(0, lower.count - suffix.count))) + suffix
            || lower.contains("\(suffix)/")
    }
}

func cleanPreview(_ value: String?) -> String? {
    guard let value else { return nil }
    let rawCompact = value
        .replacingOccurrences(of: "\n", with: " ")
        .replacingOccurrences(of: "\t", with: " ")
        .split(separator: " ")
        .joined(separator: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !rawCompact.isEmpty else { return nil }

    guard let previewCandidate = automationPreviewText(from: rawCompact) else {
        return nil
    }
    let compact = removingPluginMarkdownLinks(from: previewCandidate)
        .replacingOccurrences(of: "\n", with: " ")
        .replacingOccurrences(of: "\t", with: " ")
        .split(separator: " ")
        .joined(separator: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    guard !compact.isEmpty else { return nil }
    if compact.count <= 140 {
        return compact
    }
    return String(compact.prefix(137)) + "..."
}

func automationPreviewText(from value: String) -> String? {
    let lower = value.lowercased()
    let isAutomationPayload = lower.contains("<heartbeat")
        || lower.contains("<automation_id>")
        || lower.contains("<decision>")
    guard isAutomationPayload else { return value }

    if lower.contains("<decision>dont_notify</decision>") {
        return nil
    }
    if let message = xmlTagValue("message", in: value),
       !message.isEmpty {
        return stripXMLTags(from: message)
    }
    return nil
}

func xmlTagValue(_ tag: String, in value: String) -> String? {
    let openTag = "<\(tag)>"
    let closeTag = "</\(tag)>"
    guard let start = value.range(of: openTag, options: [.caseInsensitive]),
          let end = value.range(of: closeTag, options: [.caseInsensitive], range: start.upperBound..<value.endIndex) else {
        return nil
    }
    return String(value[start.upperBound..<end.lowerBound])
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

func stripXMLTags(from value: String) -> String {
    var result = ""
    var insideTag = false
    for character in value {
        if character == "<" {
            insideTag = true
            result.append(" ")
            continue
        }
        if character == ">" {
            insideTag = false
            continue
        }
        if !insideTag {
            result.append(character)
        }
    }
    return result
}

func removingPluginMarkdownLinks(from value: String) -> String {
    var result = ""
    var index = value.startIndex

    while index < value.endIndex {
        if value[index] == "[",
           let closeBracket = value[index...].firstIndex(of: "]") {
            let openParen = value.index(after: closeBracket)
            if openParen < value.endIndex,
               value[openParen] == "(" {
                let urlStart = value.index(after: openParen)
                if value[urlStart...].hasPrefix("plugin://"),
                   let closeParen = value[urlStart...].firstIndex(of: ")") {
                    index = value.index(after: closeParen)
                    continue
                }
            }
        }

        result.append(value[index])
        index = value.index(after: index)
    }

    return result
}

func shortFolderName(_ value: String?) -> String {
    guard let value, !value.isEmpty else { return "unknown" }
    let path = (value as NSString).standardizingPath
    let cacheKey = path as NSString
    if let cached = shortFolderNameCache.object(forKey: cacheKey) {
        return cached as String
    }
    let resolved: String
    if let projectName = codexWorktreeProjectName(from: path) ?? gitRepositoryFolderName(for: path) {
        resolved = projectName
    } else {
        let last = (path as NSString).lastPathComponent
        resolved = last.isEmpty ? value : last
    }
    shortFolderNameCache.setObject(resolved as NSString, forKey: cacheKey)
    return resolved
}

private func codexWorktreeProjectName(from path: String) -> String? {
    let components = path.split(separator: "/").map(String.init)
    guard let codexIndex = components.firstIndex(of: ".codex"),
          components.indices.contains(codexIndex + 3),
          components[codexIndex + 1] == "worktrees" else {
        return nil
    }
    let projectName = components[codexIndex + 3]
    return projectName.isEmpty ? nil : projectName
}

private func gitRepositoryFolderName(for path: String) -> String? {
    let fileManager = FileManager.default
    var folder = (path as NSString).standardizingPath
    var checkedDepth = 0
    while !folder.isEmpty, checkedDepth < 64 {
        if fileManager.fileExists(atPath: (folder as NSString).appendingPathComponent(".git")) {
            let name = (folder as NSString).lastPathComponent
            return name.isEmpty ? nil : name
        }
        let parent = (folder as NSString).deletingLastPathComponent
        guard parent != folder else { return nil }
        folder = parent
        checkedDepth += 1
    }
    return nil
}

func unique(_ urls: [URL]) -> [URL] {
    var seen = Set<String>()
    var result: [URL] = []
    for url in urls {
        let key = (url.standardizedFileURL.path as NSString).standardizingPath
        guard !seen.contains(key) else { continue }
        seen.insert(key)
        result.append(url.standardizedFileURL)
    }
    return result
}

func maxDate(_ lhs: Date, _ rhs: Date?) -> Date {
    guard let rhs else { return lhs }
    return lhs > rhs ? lhs : rhs
}

func maxOptionalDate(_ lhs: Date?, _ rhs: Date?) -> Date? {
    guard let lhs else { return rhs }
    guard let rhs else { return lhs }
    return lhs > rhs ? lhs : rhs
}

func unixDate(seconds: Double) -> Date {
    Date(timeIntervalSince1970: normalizedUnixSeconds(seconds))
}

func normalizedUnixSeconds(_ value: Double) -> Double {
    value > 10_000_000_000 ? value / 1000 : value
}

func iso8601Date(_ value: String) -> Date? {
    if let date = ISO8601DateFormatter.codexPetBarWithFractionalSeconds.date(from: value) {
        return date
    }
    return ISO8601DateFormatter.codexPetBar.date(from: value)
}

func string(_ value: Any?) -> String? {
    guard !(value is NSNull) else { return nil }
    if let value = value as? String { return value }
    if let value { return "\(value)" }
    return nil
}

func double(_ value: Any?) -> Double? {
    if let value = value as? Double { return value }
    if let value = value as? Int { return Double(value) }
    if let value = value as? Int64 { return Double(value) }
    if let value = value as? String { return Double(value) }
    return nil
}

func intValue(_ value: Any?) -> Int? {
    if let value = value as? Int { return value }
    if let value = value as? Int64 { return Int(value) }
    if let value = value as? Double { return Int(value) }
    if let value = value as? String { return Int(value) }
    return nil
}

func formatInteger(_ value: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
}

func compactTokenCount(_ value: Int) -> String {
    let double = Double(value)
    switch TaskBarSettings.tokenUnitStyle {
    case .chinese:
        if value >= 100_000_000 {
            return String(format: "%.2f亿", double / 100_000_000)
        }
        if value >= 10_000 {
            return String(format: "%.1f万", double / 10_000)
        }
        if value >= 1_000 {
            return formatInteger(value)
        }
    case .english:
        if value >= 1_000_000_000 {
            return String(format: "%.2fB", double / 1_000_000_000)
        }
        if value >= 1_000_000 {
            return String(format: "%.1fM", double / 1_000_000)
        }
        if value >= 1_000 {
            return String(format: "%.1fK", double / 1_000)
        }
    case .exact:
        return formatInteger(value)
    }
    return "\(value)"
}

func cacheRateText(for breakdown: TokenBreakdown) -> String? {
    guard breakdown.hasDetailedCounters, breakdown.input > 0 else { return nil }
    let percent = Double(breakdown.cachedInput) / Double(breakdown.input) * 100
    return String(format: "%.1f%%", percent)
}

func sqlStringLiteral(_ value: String) -> String {
    "'\(value.replacingOccurrences(of: "'", with: "''"))'"
}

func bool(_ value: Any?) -> Bool? {
    if let value = value as? Bool { return value }
    if let value = value as? Int { return value != 0 }
    if let value = value as? String {
        switch value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "true", "yes", "1":
            return true
        case "false", "no", "0":
            return false
        default:
            return nil
        }
    }
    return nil
}

func turnCount(from value: Any?) -> Int {
    if let array = value as? [Any] { return array.count }
    return Int(double(value) ?? 0)
}

func tokenBreakdown(from dict: [String: Any]) -> TokenBreakdown {
    let source = tokenUsageDictionary(from: dict)
    let totalFallback = intValue(firstValue(in: dict, keys: ["tokens_used", "tokensUsed", "tokens"]))
    let detailedKeys = [
        "input_tokens", "inputTokens",
        "cached_input_tokens", "cachedInputTokens",
        "output_tokens", "outputTokens",
        "reasoning_output_tokens", "reasoningOutputTokens"
    ]

    return TokenBreakdown(
        input: intValue(firstValue(in: source, keys: ["input_tokens", "inputTokens"])) ?? 0,
        cachedInput: intValue(firstValue(in: source, keys: ["cached_input_tokens", "cachedInputTokens"])) ?? 0,
        output: intValue(firstValue(in: source, keys: ["output_tokens", "outputTokens"])) ?? 0,
        reasoningOutput: intValue(firstValue(in: source, keys: ["reasoning_output_tokens", "reasoningOutputTokens"])) ?? 0,
        total: intValue(firstValue(in: source, keys: ["total_tokens", "totalTokens", "total"])) ?? totalFallback ?? 0,
        hasDetailedCounters: containsAnyKey(source, detailedKeys)
    )
}

func tokenUsageDictionary(from dict: [String: Any]) -> [String: Any] {
    if let usage = firstDictionary(in: dict, keys: ["total_token_usage", "totalTokenUsage", "usage", "tokenUsage", "token_usage"]) {
        return usage
    }
    if let info = dict["info"] as? [String: Any] {
        if let usage = firstDictionary(in: info, keys: ["total_token_usage", "totalTokenUsage", "usage", "tokenUsage", "token_usage"]) {
            return usage
        }
        return info
    }
    return dict
}

func firstValue(in dict: [String: Any], keys: [String]) -> Any? {
    for key in keys {
        if let value = dict[key] {
            return value
        }
    }
    return nil
}

func firstDictionary(in dict: [String: Any], keys: [String]) -> [String: Any]? {
    for key in keys {
        if let value = dict[key] as? [String: Any] {
            return value
        }
    }
    return nil
}

func containsAnyKey(_ dict: [String: Any], _ keys: [String]) -> Bool {
    keys.contains { dict.keys.contains($0) }
}

func relative(_ date: Date) -> String {
    let seconds = max(0, Int(Date().timeIntervalSince(date)))
    if seconds < 60 { return "\(seconds)s ago" }
    let minutes = seconds / 60
    if minutes < 60 { return "\(minutes)m ago" }
    let hours = minutes / 60
    if hours < 24 { return "\(hours)h ago" }
    return "\(hours / 24)d ago"
}

func relativeChinese(_ date: Date) -> String {
    let seconds = max(0, Int(Date().timeIntervalSince(date)))
    if seconds < 60 { return "\(seconds)秒前" }
    let minutes = seconds / 60
    if minutes < 60 { return "\(minutes)分钟前" }
    let hours = minutes / 60
    if hours < 24 { return "\(hours)小时前" }
    return "\(hours / 24)天前"
}

func durationSince(_ date: Date) -> String {
    let seconds = max(0, Int(Date().timeIntervalSince(date)))
    if seconds < 60 { return "\(seconds)s" }
    let minutes = seconds / 60
    let remainderSeconds = seconds % 60
    if minutes < 60 {
        return "\(minutes)m \(remainderSeconds)s"
    }
    let hours = minutes / 60
    let remainderMinutes = minutes % 60
    if hours < 24 {
        return "\(hours)h \(String(format: "%02d", remainderMinutes))m"
    }
    let days = hours / 24
    let remainderHours = hours % 24
    return "\(days)d \(remainderHours)h"
}

func durationSinceChinese(_ date: Date) -> String {
    let seconds = max(0, Int(Date().timeIntervalSince(date)))
    if seconds < 60 { return "\(seconds)秒" }
    let minutes = seconds / 60
    let remainderSeconds = seconds % 60
    if minutes < 60 {
        return "\(minutes)分 \(remainderSeconds)秒"
    }
    let hours = minutes / 60
    let remainderMinutes = minutes % 60
    if hours < 24 {
        return "\(hours)小时 \(remainderMinutes)分"
    }
    let days = hours / 24
    let remainderHours = hours % 24
    return "\(days)天 \(remainderHours)小时"
}

func compactDurationSinceChinese(_ date: Date) -> String {
    let seconds = max(0, Int(Date().timeIntervalSince(date)))
    if seconds < 60 { return "\(seconds)秒" }
    let minutes = seconds / 60
    let remainderSeconds = seconds % 60
    if minutes < 60 { return "\(minutes)分\(String(format: "%02d", remainderSeconds))秒" }
    let hours = minutes / 60
    let remainderMinutes = minutes % 60
    if hours < 24 {
        return "\(hours)时\(String(format: "%02d", remainderMinutes))分"
    }
    let days = hours / 24
    let remainderHours = hours % 24
    return "\(days)天\(remainderHours)时"
}

extension ISO8601DateFormatter {
    static let codexPetBar: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static let codexPetBarWithFractionalSeconds: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}
