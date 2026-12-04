import Cocoa

struct ContributionGridCoordinate: Hashable {
    let column: Int
    let row: Int
}

private struct ContributionGridVertex: Hashable {
    let column: Int
    let row: Int
}

struct ContributionMonthCell {
    let day: DayUsage
    let rect: NSRect
    let coordinate: ContributionGridCoordinate
}

struct ContributionMonthGridLayout {
    let coordinates: [String: ContributionGridCoordinate]
    let visualColumns: Int
}

extension UsageDetailsView {
    func drawAboutPage(content: NSRect) {
        let rows = [
            (t(.all), t(.allDescription)),
            (t(.codex), t(.codexDescription)),
            (t(.gemini), t(.geminiDescription)),
            (t(.claude), t(.claudeDescription)),
            ("API", t(.apiDescription)),
            (t(.cacheHit), t(.cacheHitDescription))
        ]
        let rect = NSRect(x: content.minX, y: content.minY + 78, width: content.width, height: 52 + CGFloat(rows.count) * 34 + 14)
        drawPanel(rect)
        drawText(t(.definitions), rect: NSRect(x: rect.minX + 16, y: rect.minY + 16, width: rect.width - 32, height: 22), font: .systemFont(ofSize: 16, weight: .bold), color: .white)
        for (index, row) in rows.enumerated() {
            let y = rect.minY + 52 + CGFloat(index) * 34
            drawText(row.0, rect: NSRect(x: rect.minX + 16, y: y, width: 92, height: 20), font: .systemFont(ofSize: 13, weight: .semibold), color: .white)
            drawText(row.1, rect: NSRect(x: rect.minX + 116, y: y, width: rect.width - 132, height: 20), font: .systemFont(ofSize: 12, weight: .medium), color: NSColor.white.withAlphaComponent(0.56))
        }

        let terminologyRect = NSRect(x: content.minX, y: rect.maxY + 16, width: content.width, height: 292)
        drawPanel(terminologyRect)
        drawText(
            terminologyTitle,
            rect: NSRect(x: terminologyRect.minX + 16, y: terminologyRect.minY + 16, width: terminologyRect.width - 32, height: 22),
            font: .systemFont(ofSize: 16, weight: .bold),
            color: .white
        )
        for (index, row) in terminologyRows.enumerated() {
            let y = terminologyRect.minY + 52 + CGFloat(index) * 48
            drawText(
                row.title,
                rect: NSRect(x: terminologyRect.minX + 16, y: y, width: 104, height: 20),
                font: .systemFont(ofSize: 13, weight: .semibold),
                color: row.color
            )
            drawMultilineText(
                row.description,
                rect: NSRect(x: terminologyRect.minX + 128, y: y - 2, width: terminologyRect.width - 144, height: 38),
                font: .systemFont(ofSize: 11.5, weight: .medium),
                color: NSColor.white.withAlphaComponent(0.58)
            )
        }

        let sourceRect = NSRect(x: content.minX, y: terminologyRect.maxY + 16, width: content.width, height: 196)
        drawPanel(sourceRect)
        drawText(t(.dataSource), rect: NSRect(x: sourceRect.minX + 16, y: sourceRect.minY + 16, width: sourceRect.width - 32, height: 22), font: .systemFont(ofSize: 16, weight: .bold), color: .white)
        drawText(t(.dataSourceLine1), rect: NSRect(x: sourceRect.minX + 16, y: sourceRect.minY + 52, width: sourceRect.width - 32, height: 20), font: .systemFont(ofSize: 12, weight: .medium), color: NSColor.white.withAlphaComponent(0.58))
        drawMultilineText(t(.dataSourceLine2), rect: NSRect(x: sourceRect.minX + 16, y: sourceRect.minY + 80, width: sourceRect.width - 32, height: 104), font: .systemFont(ofSize: 12, weight: .medium), color: NSColor.white.withAlphaComponent(0.6))
    }

    var terminologyTitle: String {
        switch AppLanguage.current {
        case .chinese: return "术语与统计口径"
        case .traditionalChinese: return "術語與統計口徑"
        case .japanese: return "用語と集計基準"
        default: return "Terminology and counting"
        }
    }

    var terminologyRows: [(title: String, description: String, color: NSColor)] {
        switch AppLanguage.current {
        case .chinese:
            return [
                ("项目", "按会话工作目录归一化的仓库或项目；同一仓库的多个 Codex worktree 会尽量合并。", accentBlue),
                ("会话", "一个 Codex rollout 或去重后的 Claude session ID。Token Meter 统一使用“会话”；Task Bar 的“任务”仅表示运行、等待或完成状态对象。", accentTeal),
                ("轮次", "会话内一次开始执行的交互，对应 Codex task_started；一个会话通常包含多个轮次。", NSColor.systemOrange),
                ("用量记录", "Codex 中一次产生正 Token 增量的 token_count，或一条去重后的 Claude assistant usage。它不是 Token 数、轮次、请求数，也不是日志中的所有原始事件。", NSColor.systemPurple),
                ("计数关系", "项目包含会话；会话包含轮次和用量记录。跨日会话会在各活跃日分别计入，但时间窗口总数仍按会话去重。", NSColor.white.withAlphaComponent(0.82))
            ]
        case .traditionalChinese:
            return [
                ("專案", "按會話工作目錄正規化的倉庫或專案；同一倉庫的多個 Codex worktree 會儘量合併。", accentBlue),
                ("會話", "一個 Codex rollout 或去重後的 Claude session ID。Token Meter 統一使用「會話」；Task Bar 的「任務」只表示執行、等待或完成狀態物件。", accentTeal),
                ("輪次", "會話內一次開始執行的互動，對應 Codex task_started；一個會話通常包含多個輪次。", NSColor.systemOrange),
                ("用量記錄", "Codex 中一次產生正 Token 增量的 token_count，或一條去重後的 Claude assistant usage。它不是 Token 數、輪次、請求數，也不是日誌中的所有原始事件。", NSColor.systemPurple),
                ("計數關係", "專案包含會話；會話包含輪次和用量記錄。跨日會話會在各活躍日分別計入，但時間視窗總數仍按會話去重。", NSColor.white.withAlphaComponent(0.82))
            ]
        case .japanese:
            return [
                ("プロジェクト", "セッションの作業ディレクトリから正規化したリポジトリまたはプロジェクト。同じリポジトリの Codex worktree は可能な限り統合します。", accentBlue),
                ("セッション", "1つの Codex rollout、または重複排除した Claude session ID。Token Meter ではこの用語に統一します。", accentTeal),
                ("ターン", "セッション内で開始された1回の実行。Codex の task_started に対応し、1セッションに複数のターンを含められます。", NSColor.systemOrange),
                ("使用量レコード", "正の Token 増分を持つ Codex の token_count、または重複排除した Claude assistant usage の1件です。Token 数、ターン数、リクエスト数、生ログの全イベント数ではありません。", NSColor.systemPurple),
                ("集計関係", "プロジェクトはセッションを含み、セッションはターンと使用量レコードを含みます。日をまたぐセッションは各活動日に現れます。", NSColor.white.withAlphaComponent(0.82))
            ]
        default:
            return [
                ("Project", "A repository or project normalized from the session working directory; Codex worktrees for the same repository are merged when possible.", accentBlue),
                ("Session", "One Codex rollout or deduplicated Claude session ID. Token Meter uses Session consistently; Task Bar uses Task only for run/wait/done state.", accentTeal),
                ("Turn", "One interaction started inside a session, corresponding to Codex task_started. A session usually contains multiple Turns.", NSColor.systemOrange),
                ("Usage record", "One Codex token_count with a positive Token delta, or one deduplicated Claude assistant usage record. It is not a Token, Turn, request, or every raw log event.", NSColor.systemPurple),
                ("Counting", "Projects contain Sessions; Sessions contain Turns and Usage records. A cross-day Session appears on each active day but remains deduplicated in the window total.", NSColor.white.withAlphaComponent(0.82))
            ]
        }
    }

    /// Pads sparse "past year" day data to a full 53-week range ending at the
    /// current calendar week's last slot, so the grid keeps fixed weekday rows
    /// while future dates stay blank.
    func paddedContributionDays(_ days: [DayUsage]) -> [DayUsage] {
        let totalDays = 53 * 7
        let formatter = dayFormatter()
        let calendar = appCalendar()
        let today = calendar.startOfDay(for: Date())
        let windowEnd = contributionWeekEnd(for: today, calendar: calendar)
        guard let windowStart = calendar.date(byAdding: .day, value: -(totalDays - 1), to: windowEnd) else {
            return days
        }
        var byKey: [String: DayUsage] = [:]
        for day in days {
            guard let date = formatter.date(from: day.day),
                  date >= windowStart,
                  date <= windowEnd else { continue }
            byKey[day.day] = day
        }
        var padded: [DayUsage] = []
        padded.reserveCapacity(totalDays)
        for offset in stride(from: totalDays - 1, through: 0, by: -1) {
            guard let date = calendar.date(byAdding: .day, value: -offset, to: windowEnd) else { continue }
            let key = formatter.string(from: date)
            padded.append(byKey[key] ?? DayUsage(day: key, usage: Usage(), turns: 0))
        }
        return padded
    }

    func contributionWeekEnd(for date: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: date)
        guard let weekStart = calendar.dateInterval(of: .weekOfYear, for: day)?.start,
              let weekEnd = calendar.date(byAdding: .day, value: 6, to: weekStart) else {
            return day
        }
        return weekEnd
    }

    func isFutureContributionDay(_ day: String, formatter: DateFormatter, calendar: Calendar, today: Date) -> Bool {
        guard let date = formatter.date(from: day) else { return false }
        return calendar.compare(date, to: today, toGranularity: .day) == .orderedDescending
    }

    func isTodayContributionDay(_ day: String, formatter: DateFormatter, calendar: Calendar, today: Date) -> Bool {
        guard let date = formatter.date(from: day) else { return false }
        return calendar.isDate(date, inSameDayAs: today)
    }

    /// Aggregates the padded contribution days into the same 7-day columns the
    /// grid renders, so week selection maps 1:1 to what the user clicked.
    func contributionWeekColumns(in report: TokenReport) -> [ContributionWeekSummary] {
        let days = paddedContributionDays(report.byDay)
        guard !days.isEmpty else { return [] }
        let formatter = dayFormatter()
        let calendar = appCalendar()
        let today = calendar.startOfDay(for: Date())
        var result: [ContributionWeekSummary] = []
        var index = 0
        while index < days.count {
            let slice = Array(days[index..<min(index + 7, days.count)])
            let visibleDays = slice.filter { !isFutureContributionDay($0.day, formatter: formatter, calendar: calendar, today: today) }
            guard !visibleDays.isEmpty else {
                index += 7
                continue
            }
            var usage = Usage()
            var turns = 0
            var activeDays = 0
            var total: Int64 = 0
            for day in visibleDays {
                usage.add(day.usage)
                turns += day.turns
                total += day.usage.total
                if day.usage.total > 0 {
                    activeDays += 1
                }
            }
            result.append(ContributionWeekSummary(
                key: visibleDays.first?.day ?? "",
                startDay: visibleDays.first?.day ?? "",
                endDay: visibleDays.last?.day ?? "",
                usage: usage,
                total: total,
                activeDays: activeDays,
                turns: turns,
                days: visibleDays,
                hitRect: .zero,
                cellRects: []
            ))
            index += 7
        }
        return result
    }

    func selectedCalendarRangeSummary() -> ContributionWeekSummary? {
        guard let snapshot, selectedContributionDays.count > 1 else { return nil }
        let report = calendarReport(for: snapshot)
        let selected = paddedContributionDays(report.byDay)
            .filter { selectedContributionDays.contains($0.day) }
            .sorted { $0.day < $1.day }
        guard let first = selected.first, let last = selected.last else { return nil }

        var usage = Usage()
        var turns = 0
        var activeDays = 0
        for day in selected {
            usage.add(day.usage)
            turns += day.turns
            if day.usage.total > 0 {
                activeDays += 1
            }
        }
        return ContributionWeekSummary(
            key: first.day,
            startDay: first.day,
            endDay: last.day,
            usage: usage,
            total: usage.total,
            activeDays: activeDays,
            turns: turns,
            days: selected,
            hitRect: .zero,
            cellRects: []
        )
    }

    func isContributionWeekFullySelected(_ summary: ContributionWeekSummary) -> Bool {
        guard selectedContributionMonths.isEmpty,
              selectedContributionDays.count > 1,
              !summary.days.isEmpty else { return false }
        return summary.days.allSatisfy { selectedContributionDays.contains($0.day) }
    }

    /// Lays out each calendar month as its own mini heatmap. The first day of
    /// every month keeps its real weekday row, the last week ends naturally,
    /// and one empty visual column separates neighboring months.
    func contributionMonthGridLayout(days: [DayUsage], useCalendarGrid: Bool, fallbackColumns: Int) -> ContributionMonthGridLayout {
        guard useCalendarGrid else {
            let coordinates = Dictionary(uniqueKeysWithValues: days.enumerated().map { index, day in
                (day.day, ContributionGridCoordinate(column: index % max(fallbackColumns, 1), row: index / max(fallbackColumns, 1)))
            })
            return ContributionMonthGridLayout(coordinates: coordinates, visualColumns: fallbackColumns)
        }

        let formatter = dayFormatter()
        let calendar = appCalendar()
        var orderedMonths: [String] = []
        var daysByMonth: [String: [(day: DayUsage, date: Date)]] = [:]
        for day in days {
            guard let date = formatter.date(from: day.day) else { continue }
            let month = String(day.day.prefix(7))
            if daysByMonth[month] == nil {
                orderedMonths.append(month)
            }
            daysByMonth[month, default: []].append((day, date))
        }

        var coordinates: [String: ContributionGridCoordinate] = [:]
        var nextColumn = 0
        for (monthIndex, month) in orderedMonths.enumerated() {
            guard let monthDays = daysByMonth[month], !monthDays.isEmpty,
                  let representative = monthDays.first?.date,
                  let monthInterval = calendar.dateInterval(of: .month, for: representative),
                  let weekInterval = calendar.dateInterval(of: .weekOfYear, for: monthInterval.start) else { continue }

            let weekdayOffset = max(0, calendar.dateComponents([.day], from: weekInterval.start, to: monthInterval.start).day ?? 0)
            let localColumns = monthDays.compactMap { entry -> Int? in
                let dayOfMonth = calendar.component(.day, from: entry.date)
                return (weekdayOffset + max(dayOfMonth - 1, 0)) / 7
            }
            guard let minimumLocalColumn = localColumns.min(),
                  let maximumLocalColumn = localColumns.max() else { continue }

            for entry in monthDays {
                let dayOfMonth = calendar.component(.day, from: entry.date)
                let slot = weekdayOffset + max(dayOfMonth - 1, 0)
                coordinates[entry.day.day] = ContributionGridCoordinate(
                    column: nextColumn + slot / 7 - minimumLocalColumn,
                    row: slot % 7
                )
            }
            nextColumn += maximumLocalColumn - minimumLocalColumn + 1
            if monthIndex < orderedMonths.count - 1 {
                nextColumn += 1
            }
        }
        return ContributionMonthGridLayout(coordinates: coordinates, visualColumns: max(nextColumn, 1))
    }

    func drawContributionGrid(report: TokenReport, rect: NSRect, title: String, compact: Bool) {
        drawPanel(rect)
        drawText(title, rect: NSRect(x: rect.minX + 16, y: rect.minY + 12, width: rect.width - 32, height: 20), font: .systemFont(ofSize: 15, weight: .bold), color: .white)
        guard !report.byDay.isEmpty else {
            drawText(t(.noDailyTokenData), rect: NSRect(x: rect.minX + 16, y: rect.minY + 52, width: rect.width - 32, height: 18), font: .systemFont(ofSize: 12, weight: .medium), color: NSColor.white.withAlphaComponent(0.48))
            return
        }
        let days = paddedContributionDays(report.byDay)

        let maxTotal = max(days.map { $0.usage.total }.max() ?? 1, 1)
        let formatter = dayFormatter()
        let calendar = appCalendar()
        let today = calendar.startOfDay(for: Date())
        let useCalendarGrid = !compact || days.count > 90
        let enableDayHover = selectedSection == .overview && compact
        let enableWeekSelection = selectedSection == .calendar && !compact && useCalendarGrid
        let fallbackColumns = useCalendarGrid ? Int(ceil(Double(days.count) / 7.0)) : min(days.count, 15)
        let rows = useCalendarGrid ? 7 : Int(ceil(Double(days.count) / Double(max(fallbackColumns, 1))))
        let gap: CGFloat = useCalendarGrid ? (compact ? 2 : 3) : 6
        let monthLayout = contributionMonthGridLayout(days: days, useCalendarGrid: useCalendarGrid, fallbackColumns: fallbackColumns)
        let visualColumns = monthLayout.visualColumns
        let left: CGFloat = compact ? 18 : 26
        let right: CGFloat = compact ? 18 : 26
        let top: CGFloat = compact ? 42 : 58
        let bottom: CGFloat = compact ? 44 : 50
        let availableW = max(40, rect.width - left - right)
        let availableH = max(40, rect.height - top - bottom)
        let square = min(
            compact ? 16 : 18,
            floor(min((availableW - gap * CGFloat(max(visualColumns - 1, 0))) / CGFloat(max(visualColumns, 1)), (availableH - gap * CGFloat(max(rows - 1, 0))) / CGFloat(max(rows, 1))))
        )
        let gridH = CGFloat(rows) * square + CGFloat(max(rows - 1, 0)) * gap
        let startX = rect.minX + left
        let startY = rect.minY + top
        let gridW = CGFloat(visualColumns) * square + CGFloat(max(visualColumns - 1, 0)) * gap
        if enableWeekSelection {
            contributionGridSelectionRect = NSRect(
                x: startX - gap / 2,
                y: startY - 24,
                width: gridW + gap,
                height: gridH + 24 + gap / 2
            )
        }
        var cells: [ContributionMonthCell] = []
        var weekCells: [Int: [NSRect]] = [:]
        var weekStartDays: [Int: String] = [:]
        var weekEndDays: [Int: String] = [:]
        var weekUsages: [Int: Usage] = [:]
        var weekTotals: [Int: Int64] = [:]
        var weekActiveDays: [Int: Int] = [:]
        var weekTurns: [Int: Int] = [:]
        var weekDays: [Int: [DayUsage]] = [:]

        for (index, day) in days.enumerated() {
            let fallbackCoordinate = ContributionGridCoordinate(
                column: useCalendarGrid ? index / 7 : index % max(fallbackColumns, 1),
                row: useCalendarGrid ? index % 7 : index / max(fallbackColumns, 1)
            )
            let coordinate = monthLayout.coordinates[day.day] ?? fallbackCoordinate
            let col = coordinate.column
            let row = coordinate.row
            let isFuture = isFutureContributionDay(day.day, formatter: formatter, calendar: calendar, today: today)
            guard !isFuture else { continue }
            let cell = NSRect(x: startX + CGFloat(col) * (square + gap), y: startY + CGFloat(row) * (square + gap), width: square, height: square)
            cells.append(ContributionMonthCell(day: day, rect: cell, coordinate: coordinate))
            if enableWeekSelection || day.usage.total > 0 || day.turns > 0 {
                contributionDayRects[day.day] = cell
                if enableDayHover {
                    contributionDaySummaries[day.day] = ContributionDaySummary(day: day, hitRect: cell)
                }
            }
            if enableWeekSelection {
                weekCells[col, default: []].append(cell)
                if weekStartDays[col] == nil {
                    weekStartDays[col] = day.day
                }
                weekEndDays[col] = day.day
                if weekUsages[col] == nil {
                    weekUsages[col] = Usage()
                }
                weekUsages[col]?.add(day.usage)
                weekTotals[col, default: 0] += day.usage.total
                weekTurns[col, default: 0] += day.turns
                weekDays[col, default: []].append(day)
                if day.usage.total > 0 {
                    weekActiveDays[col, default: 0] += 1
                }
            }
        }

        if enableWeekSelection {
            var summaries: [String: ContributionWeekSummary] = [:]
            for column in 0..<visualColumns {
                guard let rects = weekCells[column], !rects.isEmpty else { continue }
                let hasUsage = (weekTotals[column] ?? 0) > 0
                let isSelectedDebugWeek = includesEmptyContributionWeeksForDebug
                    && (weekDays[column] ?? []).allSatisfy { selectedContributionDays.contains($0.day) }
                guard hasUsage || isSelectedDebugWeek else { continue }
                let key = weekStartDays[column] ?? ""
                let unionRect = rects.dropFirst().reduce(rects[0]) { partial, cell in
                    partial.union(cell)
                }.insetBy(dx: -gap / 2, dy: -gap / 2)
                summaries[key] = ContributionWeekSummary(
                    key: key,
                    startDay: weekStartDays[column] ?? "",
                    endDay: weekEndDays[column] ?? "",
                    usage: weekUsages[column] ?? Usage(total: weekTotals[column] ?? 0),
                    total: weekTotals[column] ?? 0,
                    activeDays: weekActiveDays[column] ?? 0,
                    turns: weekTurns[column] ?? 0,
                    days: weekDays[column] ?? [],
                    hitRect: unionRect,
                    cellRects: rects
                )
            }
            contributionWeekSummaries = summaries
            let fullySelectedWeekDays = Set(summaries.values
                .filter { isContributionWeekFullySelected($0) }
                .flatMap { $0.days.map(\.day) })
            let fullySelectedWeekCells = cells.filter { fullySelectedWeekDays.contains($0.day.day) }
            for component in contributionConnectedCellComponents(fullySelectedWeekCells) {
                drawContributionSelectionOutline(cells: component, gap: gap)
            }
            for (key, summary) in summaries {
                let center = CGPoint(x: summary.hitRect.midX, y: startY - 11)
                let isSelected = isContributionWeekFullySelected(summary)
                let isPartiallySelected = selectedContributionMonths.isEmpty
                    && summary.days.contains { selectedContributionDays.contains($0.day) }
                let radius: CGFloat = isSelected ? 3.5 : 3
                let dotRect = NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                if isSelected {
                    accentTeal.setFill()
                } else if isPartiallySelected {
                    accentTeal.withAlphaComponent(0.58).setFill()
                } else {
                    NSColor.white.withAlphaComponent(0.32).setFill()
                }
                NSBezierPath(ovalIn: dotRect).fill()
                if isSelected {
                    accentTeal.withAlphaComponent(0.40).setStroke()
                    let ring = NSBezierPath(ovalIn: dotRect.insetBy(dx: -2.5, dy: -2.5))
                    ring.lineWidth = 1.5
                    ring.stroke()
                }
                contributionWeekDotRects[key] = NSRect(x: center.x - 7, y: center.y - 7, width: 14, height: 14)
            }
            updateContributionWeekHoverOverlay()
        }

        drawSelectedContributionMonthOutline(cells: cells, gap: gap)

        for cellData in cells {
            let day = cellData.day
            let cell = cellData.rect
            let intensity = Double(day.usage.total) / Double(maxTotal)
            contributionColor(intensity).setFill()
            NSBezierPath(roundedRect: cell, xRadius: 3, yRadius: 3).fill()
            if selectedContributionDays.count > 1 && selectedContributionDays.contains(day.day) {
                accentTeal.withAlphaComponent(0.24).setFill()
                NSBezierPath(roundedRect: cell.insetBy(dx: 1, dy: 1), xRadius: 2.5, yRadius: 2.5).fill()
            } else if selectedContributionDays.count <= 1 && day.day == selectedDay {
                NSColor.white.withAlphaComponent(0.92).setStroke()
                let path = NSBezierPath(roundedRect: cell.insetBy(dx: -2, dy: -2), xRadius: 5, yRadius: 5)
                path.lineWidth = 2
                path.stroke()
            } else if isTodayContributionDay(day.day, formatter: formatter, calendar: calendar, today: today) {
                accentTeal.withAlphaComponent(0.82).setStroke()
                let path = NSBezierPath(roundedRect: cell.insetBy(dx: -1, dy: -1), xRadius: 4, yRadius: 4)
                path.lineWidth = 1.5
                path.stroke()
            } else if enableDayHover && day.day == hoveredContributionDay {
                NSColor.white.withAlphaComponent(0.72).setStroke()
                let path = NSBezierPath(roundedRect: cell.insetBy(dx: -2, dy: -2), xRadius: 5, yRadius: 5)
                path.lineWidth = 1.5
                path.stroke()
            }
        }

        if enableWeekSelection, let marquee = contributionMarqueeRect {
            accentTeal.withAlphaComponent(0.10).setFill()
            NSBezierPath(roundedRect: marquee, xRadius: 5, yRadius: 5).fill()
            accentTeal.withAlphaComponent(0.86).setStroke()
            let path = NSBezierPath(roundedRect: marquee.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5)
            path.lineWidth = 1
            path.stroke()
        }

        let labelY = min(startY + gridH + 10, rect.maxY - 38)
        let hintY = min(labelY + 18, rect.maxY - 20)
        drawContributionMonthLabels(cells: cells, y: labelY)
        drawText(t(.usageIntensityHint), rect: NSRect(x: startX, y: hintY, width: max(0, rect.maxX - startX - right), height: 16), font: .systemFont(ofSize: 11, weight: .medium), color: NSColor.white.withAlphaComponent(0.42))
        if enableDayHover,
           let hoveredContributionDay,
           let summary = contributionDaySummaries[hoveredContributionDay] {
            drawContributionDayTooltip(summary, container: rect)
        }
    }

    func drawContributionDayTooltip(_ summary: ContributionDaySummary, container: NSRect) {
        let width: CGFloat = 214
        let height: CGFloat = 108
        let gap: CGFloat = 12
        var origin = CGPoint(x: summary.hitRect.maxX + gap, y: summary.hitRect.midY - height / 2)
        if origin.x + width > container.maxX - 12 {
            origin.x = summary.hitRect.minX - gap - width
        }
        if origin.x < container.minX + 12 {
            origin.x = summary.hitRect.midX - width / 2
            origin.y = summary.hitRect.minY - height - gap
        }
        if origin.y < container.minY + 10 {
            origin.y = summary.hitRect.maxY + gap
        }
        origin.x = max(container.minX + 12, min(origin.x, container.maxX - width - 12))
        origin.y = max(container.minY + 10, min(origin.y, container.maxY - height - 10))
        let tooltipRect = NSRect(origin: origin, size: NSSize(width: width, height: height))

        NSColor(calibratedWhite: 0.055, alpha: 0.97).setFill()
        NSBezierPath(roundedRect: tooltipRect, xRadius: 8, yRadius: 8).fill()
        NSColor.white.withAlphaComponent(0.14).setStroke()
        let border = NSBezierPath(roundedRect: tooltipRect.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 1
        border.stroke()

        let day = summary.day
        let apiEstimate = contributionDayAPIEstimate(day)
        let rows: [(String, String)] = [
            ("Token", compactDashboardTotal(day.usage.total)),
            (contributionInputTokenLabel(), compactDashboardTotal(day.usage.input)),
            (contributionOutputTokenLabel(), compactDashboardTotal(day.usage.output)),
            (contributionAPIAmountLabel(), apiEstimate.hasPricedUsage ? displayAPIMoney(apiEstimate.usdValue, source: selectedDetailsSource) : "--")
        ]
        drawText(localizedContributionDate(day.day), rect: NSRect(x: tooltipRect.minX + 10, y: tooltipRect.minY + 8, width: tooltipRect.width - 20, height: 14), font: .systemFont(ofSize: 10, weight: .semibold), color: NSColor.white.withAlphaComponent(0.82))
        for (index, row) in rows.enumerated() {
            let y = tooltipRect.minY + 27 + CGFloat(index) * 16
            drawText(row.0, rect: NSRect(x: tooltipRect.minX + 10, y: y, width: 84, height: 14), font: .systemFont(ofSize: 10, weight: .medium), color: NSColor.white.withAlphaComponent(0.52))
            drawRight(row.1, rect: NSRect(x: tooltipRect.minX + 92, y: y - 1, width: tooltipRect.width - 102, height: 15), color: NSColor.white.withAlphaComponent(0.86), font: .monospacedDigitSystemFont(ofSize: 10, weight: .semibold))
        }
        drawText(t(.clickForDetails), rect: NSRect(x: tooltipRect.minX + 10, y: tooltipRect.maxY - 18, width: tooltipRect.width - 20, height: 13), font: .systemFont(ofSize: 9, weight: .medium), color: accentTeal.withAlphaComponent(0.74))
    }

    func contributionDayAPIEstimate(_ day: DayUsage) -> APICostEstimate {
        guard let snapshot, usesProfileAPIReport(for: snapshot) else {
            return APICostEstimator.estimate(day: day)
        }
        let localDay = snapshot.codex.byDay.first { $0.day == day.day }
        return profileAPIDayEstimate(profileDay: day, localDay: localDay)
    }

    func contributionPlanAmountLabel() -> String {
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            return "对应金额"
        case .japanese:
            return "対応金額"
        default:
            return "Plan value"
        }
    }

    func contributionInputTokenLabel() -> String {
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            return "输入 Token"
        case .japanese:
            return "入力 Token"
        default:
            return "Input Token"
        }
    }

    func contributionOutputTokenLabel() -> String {
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            return "输出 Token"
        case .japanese:
            return "出力 Token"
        default:
            return "Output Token"
        }
    }

    func contributionAPIAmountLabel() -> String {
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            return "API 金额"
        case .japanese:
            return "API 金額"
        default:
            return "API cost"
        }
    }

    func contributionWeekRangeLabel(_ summary: ContributionWeekSummary) -> String {
        let range: String
        if let start = dayFormatter().date(from: summary.startDay),
           let end = dayFormatter().date(from: summary.endDay) {
            let calendar = appCalendar()
            let sameYear = calendar.component(.year, from: start) == calendar.component(.year, from: end)
            switch AppLanguage.current {
            case .chinese, .traditionalChinese:
                let year = calendar.component(.year, from: start)
                let startMonth = calendar.component(.month, from: start)
                let startDay = calendar.component(.day, from: start)
                let endMonth = calendar.component(.month, from: end)
                let endDay = calendar.component(.day, from: end)
                range = sameYear
                    ? "\(year)年\(startMonth)月\(startDay)日 - \(endMonth)月\(endDay)日"
                    : "\(localizedContributionDate(summary.startDay)) - \(localizedContributionDate(summary.endDay))"
            case .japanese:
                let year = calendar.component(.year, from: start)
                let startMonth = calendar.component(.month, from: start)
                let startDay = calendar.component(.day, from: start)
                let endMonth = calendar.component(.month, from: end)
                let endDay = calendar.component(.day, from: end)
                range = sameYear
                    ? "\(year)年\(startMonth)月\(startDay)日 - \(endMonth)月\(endDay)日"
                    : "\(localizedContributionDate(summary.startDay)) - \(localizedContributionDate(summary.endDay))"
            default:
                let formatter = DateFormatter()
                formatter.timeZone = appTimeZone()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "MMM d"
                range = sameYear
                    ? "\(formatter.string(from: start)) - \(formatter.string(from: end)), \(calendar.component(.year, from: start))"
                    : "\(localizedContributionDate(summary.startDay)) - \(localizedContributionDate(summary.endDay))"
            }
        } else {
            range = "\(summary.startDay) - \(summary.endDay)"
        }
        guard !isSingleCalendarWeek(summary) else { return range }
        let suffix: String
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            suffix = "\(summary.days.count) 天"
        case .japanese:
            suffix = "\(summary.days.count)日"
        default:
            suffix = "\(summary.days.count) days"
        }
        return "\(range) · \(suffix)"
    }

    func isSingleCalendarWeek(_ summary: ContributionWeekSummary) -> Bool {
        guard summary.days.count == 7,
              let start = dayFormatter().date(from: summary.startDay),
              let end = dayFormatter().date(from: summary.endDay),
              let interval = appCalendar().dateInterval(of: .weekOfYear, for: start) else {
            return false
        }
        return appCalendar().isDate(start, inSameDayAs: interval.start)
            && appCalendar().dateComponents([.day], from: start, to: end).day == 6
    }

    enum ContributionWeekMetric {
        case tokens
        case activeDays
        case average
        case inputOutput
        case cache
        case turns
    }

    func contributionWeekLabel(_ metric: ContributionWeekMetric) -> String {
        switch (metric, AppLanguage.current) {
        case (.tokens, .chinese), (.tokens, .traditionalChinese): return "Token"
        case (.tokens, .japanese): return "Token"
        case (.tokens, _): return "Tokens"
        case (.activeDays, .chinese), (.activeDays, .traditionalChinese): return "活跃天数"
        case (.activeDays, .japanese): return "利用日数"
        case (.activeDays, _): return "Active days"
        case (.average, .chinese), (.average, .traditionalChinese): return "日均"
        case (.average, .japanese): return "日平均"
        case (.average, _): return "Daily avg"
        case (.inputOutput, .chinese), (.inputOutput, .traditionalChinese): return "输入/输出"
        case (.inputOutput, .japanese): return "入力/出力"
        case (.inputOutput, _): return "Input/output"
        case (.cache, .chinese), (.cache, .traditionalChinese): return "缓存命中"
        case (.cache, .japanese): return "キャッシュ"
        case (.cache, _): return "Cache hit"
        case (.turns, .chinese), (.turns, .traditionalChinese): return "轮次"
        case (.turns, .japanese): return "ターン"
        case (.turns, _): return "Turns"
        }
    }

    func contributionWeekPlanValue(_ summary: ContributionWeekSummary) -> Double? {
        guard let snapshot,
              !summary.days.isEmpty else {
            return nil
        }
        let report = calendarReport(for: snapshot)
        guard let estimator = CostEstimator(
            report: report,
            limit: sourceCostLimit(for: snapshot),
            quotaReferenceReport: sourceCostReferenceReport(for: snapshot),
            monthlyCost: AppSettings.monthlyPlanCost(for: selectedDetailsSource),
            paymentStartDay: AppSettings.paymentStartDay(for: selectedDetailsSource)
        ) else {
            return nil
        }
        var totalsByWeek: [Date: Int64] = [:]
        for day in summary.days {
            guard let date = dayFormatter().date(from: day.day),
                  let weekStart = appCalendar().dateInterval(of: .weekOfYear, for: date)?.start else {
                continue
            }
            totalsByWeek[weekStart, default: 0] += day.usage.total
        }
        guard !totalsByWeek.isEmpty else { return nil }
        return totalsByWeek.reduce(0) { partial, entry in
            partial + estimator.weeklyUsedValue(forWeekStart: entry.key, total: entry.value)
        }
    }

    func contributionWeekAPIEstimate(_ summary: ContributionWeekSummary) -> APICostEstimate {
        var estimate = APICostEstimate()
        if summary.days.isEmpty {
            estimate.add(APICostEstimator.estimate(day: DayUsage(day: summary.startDay, usage: summary.usage, turns: summary.turns)))
            return estimate
        }
        for day in summary.days {
            estimate.add(contributionDayAPIEstimate(day))
        }
        return estimate
    }

    func localizedContributionDate(_ day: String) -> String {
        guard let date = dayFormatter().date(from: day) else { return day }
        let formatter = DateFormatter()
        formatter.timeZone = appTimeZone()
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "yyyy年M月d日"
        case .japanese:
            formatter.locale = Locale(identifier: "ja_JP")
            formatter.dateFormat = "yyyy年M月d日"
        default:
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMM d, yyyy"
        }
        return formatter.string(from: date)
    }

    func contributionGridPreferredHeight(report: TokenReport, width: CGFloat, compact: Bool) -> CGFloat {
        guard !report.byDay.isEmpty else {
            return compact ? 112 : 128
        }
        let days = paddedContributionDays(report.byDay)
        let useCalendarGrid = !compact || days.count > 90
        let fallbackColumns = useCalendarGrid ? Int(ceil(Double(days.count) / 7.0)) : min(days.count, 15)
        let rows = useCalendarGrid ? 7 : Int(ceil(Double(days.count) / Double(max(fallbackColumns, 1))))
        let gap: CGFloat = useCalendarGrid ? (compact ? 2 : 3) : 6
        let visualColumns = contributionMonthGridLayout(days: days, useCalendarGrid: useCalendarGrid, fallbackColumns: fallbackColumns).visualColumns
        let left: CGFloat = compact ? 18 : 26
        let right: CGFloat = compact ? 18 : 26
        let top: CGFloat = compact ? 42 : 58
        let availableW = max(40, width - left - right)
        let square = min(
            compact ? 16 : 18,
            floor((availableW - gap * CGFloat(max(visualColumns - 1, 0))) / CGFloat(max(visualColumns, 1)))
        )
        let gridH = CGFloat(rows) * max(6, square) + CGFloat(max(rows - 1, 0)) * gap
        let labelAndHintHeight: CGFloat = compact ? 48 : 54
        return ceil(top + gridH + labelAndHintHeight)
    }

    func drawContributionMonthLabels(cells: [ContributionMonthCell], y: CGFloat) {
        var orderedMonths: [String] = []
        var cellsByMonth: [String: [ContributionMonthCell]] = [:]
        for cell in cells {
            let month = String(cell.day.day.prefix(7))
            if cellsByMonth[month] == nil {
                orderedMonths.append(month)
            }
            cellsByMonth[month, default: []].append(cell)
            contributionMonthDays[month, default: []].insert(cell.day.day)
        }
        for month in orderedMonths {
            guard let monthCells = cellsByMonth[month], let first = monthCells.first else { continue }
            let monthRect = monthCells.dropFirst().reduce(first.rect) { partial, cell in
                partial.union(cell.rect)
            }
            let label = contributionMonthLabel(for: first.day.day)
            let labelFont = NSFont.systemFont(ofSize: 10, weight: .semibold)
            let textWidth = ceil((label as NSString).size(withAttributes: [.font: labelFont]).width)
            let labelWidth = max(26, textWidth + 14)
            let labelRect = NSRect(x: monthRect.midX - labelWidth / 2, y: y, width: labelWidth, height: 14)
            let isSelected = selectedContributionMonths.contains(month)
            if isSelected {
                accentBlue.withAlphaComponent(0.88).setFill()
                NSBezierPath(roundedRect: labelRect.insetBy(dx: -3, dy: -3), xRadius: 5, yRadius: 5).fill()
            }
            drawCentered(label, rect: labelRect, font: labelFont, color: isSelected ? .white : NSColor.white.withAlphaComponent(0.44))
            contributionMonthLabelRects[month] = labelRect.insetBy(dx: -4, dy: -4)
        }
    }

    func drawSelectedContributionMonthOutline(cells: [ContributionMonthCell], gap: CGFloat) {
        guard !selectedContributionMonths.isEmpty else { return }
        for month in selectedContributionMonths {
            let selectedCells = cells.filter { String($0.day.day.prefix(7)) == month }
            guard !selectedCells.isEmpty else { continue }
            let components = contributionConnectedCellComponents(selectedCells)
            if components.count == 1, let component = components.first {
                drawContributionSelectionOutline(cells: component, gap: gap)
            } else {
                drawConnectedContributionSelectionOutline(components: components, gap: gap)
            }
        }
    }

    func drawConnectedContributionSelectionOutline(
        components: [[ContributionMonthCell]],
        gap: CGFloat
    ) {
        let outerPath = NSBezierPath()
        let innerPath = NSBezierPath()
        for component in components {
            if let path = contributionSelectionOutlinePath(cells: component, gap: gap, extraOutset: 4) {
                outerPath.append(path)
            }
            if let path = contributionSelectionOutlinePath(cells: component, gap: gap, extraOutset: 2.5) {
                innerPath.append(path)
            }
        }
        guard !outerPath.isEmpty, !innerPath.isEmpty else { return }

        accentTeal.withAlphaComponent(0.70).setFill()
        outerPath.fill()
        panelSurfaceColor.withAlphaComponent(1).setFill()
        innerPath.fill()
        accentTeal.withAlphaComponent(0.14).setFill()
        innerPath.fill()
    }

    func contributionConnectedCellComponents(_ cells: [ContributionMonthCell]) -> [[ContributionMonthCell]] {
        let cellsByCoordinate = Dictionary(uniqueKeysWithValues: cells.map { ($0.coordinate, $0) })
        var remaining = Set(cellsByCoordinate.keys)
        var components: [[ContributionMonthCell]] = []
        while let start = remaining.first {
            var queue = [start]
            var component: [ContributionMonthCell] = []
            remaining.remove(start)
            while !queue.isEmpty {
                let coordinate = queue.removeLast()
                if let cell = cellsByCoordinate[coordinate] {
                    component.append(cell)
                }
                let neighbors = [
                    ContributionGridCoordinate(column: coordinate.column - 1, row: coordinate.row),
                    ContributionGridCoordinate(column: coordinate.column + 1, row: coordinate.row),
                    ContributionGridCoordinate(column: coordinate.column, row: coordinate.row - 1),
                    ContributionGridCoordinate(column: coordinate.column, row: coordinate.row + 1)
                ]
                for neighbor in neighbors where remaining.remove(neighbor) != nil {
                    queue.append(neighbor)
                }
            }
            if !component.isEmpty {
                components.append(component)
            }
        }
        return components
    }

    func drawContributionSelectionOutline(
        cells selectedCells: [ContributionMonthCell],
        gap: CGFloat,
        extraOutset: CGFloat = 4
    ) {
        guard let path = contributionSelectionOutlinePath(
            cells: selectedCells,
            gap: gap,
            extraOutset: extraOutset
        ) else { return }
        accentTeal.withAlphaComponent(0.14).setFill()
        path.fill()
        path.lineWidth = 1.5
        path.lineJoinStyle = .round
        accentTeal.withAlphaComponent(0.70).setStroke()
        path.stroke()
    }

    func contributionSelectionOutlinePath(
        cells selectedCells: [ContributionMonthCell],
        gap: CGFloat,
        extraOutset: CGFloat
    ) -> NSBezierPath? {
        guard !selectedCells.isEmpty else { return nil }
        let coordinates = Set(selectedCells.map(\.coordinate))
        var nextVertex: [ContributionGridVertex: ContributionGridVertex] = [:]
        for cell in selectedCells {
            let column = cell.coordinate.column
            let row = cell.coordinate.row
            if !coordinates.contains(ContributionGridCoordinate(column: column, row: row - 1)) {
                nextVertex[ContributionGridVertex(column: column, row: row)] = ContributionGridVertex(column: column + 1, row: row)
            }
            if !coordinates.contains(ContributionGridCoordinate(column: column + 1, row: row)) {
                nextVertex[ContributionGridVertex(column: column + 1, row: row)] = ContributionGridVertex(column: column + 1, row: row + 1)
            }
            if !coordinates.contains(ContributionGridCoordinate(column: column, row: row + 1)) {
                nextVertex[ContributionGridVertex(column: column + 1, row: row + 1)] = ContributionGridVertex(column: column, row: row + 1)
            }
            if !coordinates.contains(ContributionGridCoordinate(column: column - 1, row: row)) {
                nextVertex[ContributionGridVertex(column: column, row: row + 1)] = ContributionGridVertex(column: column, row: row)
            }
        }

        guard let firstVertex = nextVertex.keys.min(by: { ($0.column, $0.row) < ($1.column, $1.row) }) else { return nil }
        var vertices: [ContributionGridVertex] = [firstVertex]
        var current = firstVertex
        repeat {
            guard let next = nextVertex[current] else { return nil }
            current = next
            if current != firstVertex {
                vertices.append(current)
            }
        } while current != firstVertex && vertices.count <= nextVertex.count + 1
        guard vertices.count >= 4 else { return nil }

        var simplified: [ContributionGridVertex] = []
        for index in vertices.indices {
            let previous = vertices[(index - 1 + vertices.count) % vertices.count]
            let vertex = vertices[index]
            let next = vertices[(index + 1) % vertices.count]
            let continuesHorizontally = previous.row == vertex.row && vertex.row == next.row
            let continuesVertically = previous.column == vertex.column && vertex.column == next.column
            if !continuesHorizontally && !continuesVertically {
                simplified.append(vertex)
            }
        }
        guard simplified.count >= 4, let firstCell = selectedCells.first else { return nil }

        let stepX = firstCell.rect.width + gap
        let stepY = firstCell.rect.height + gap
        let originX = firstCell.rect.minX - CGFloat(firstCell.coordinate.column) * stepX - gap / 2
        let originY = firstCell.rect.minY - CGFloat(firstCell.coordinate.row) * stepY - gap / 2
        let rawPoints = simplified.map { vertex in
            CGPoint(
                x: originX + CGFloat(vertex.column) * stepX,
                y: originY + CGFloat(vertex.row) * stepY
            )
        }
        let points = rawPoints.indices.map { index -> CGPoint in
            let previous = rawPoints[(index - 1 + rawPoints.count) % rawPoints.count]
            let point = rawPoints[index]
            let next = rawPoints[(index + 1) % rawPoints.count]
            let incomingLength = max(hypot(point.x - previous.x, point.y - previous.y), 1)
            let outgoingLength = max(hypot(next.x - point.x, next.y - point.y), 1)
            let incomingX = (point.x - previous.x) / incomingLength
            let incomingY = (point.y - previous.y) / incomingLength
            let outgoingX = (next.x - point.x) / outgoingLength
            let outgoingY = (next.y - point.y) / outgoingLength
            return CGPoint(
                x: point.x + (incomingY + outgoingY) * extraOutset,
                y: point.y - (incomingX + outgoingX) * extraOutset
            )
        }
        let path = NSBezierPath()
        for index in points.indices {
            let previous = points[(index - 1 + points.count) % points.count]
            let point = points[index]
            let next = points[(index + 1) % points.count]
            let incomingLength = hypot(point.x - previous.x, point.y - previous.y)
            let outgoingLength = hypot(next.x - point.x, next.y - point.y)
            let radius = min(7, incomingLength / 2, outgoingLength / 2)
            let before = CGPoint(
                x: point.x - (point.x - previous.x) / max(incomingLength, 1) * radius,
                y: point.y - (point.y - previous.y) / max(incomingLength, 1) * radius
            )
            let after = CGPoint(
                x: point.x + (next.x - point.x) / max(outgoingLength, 1) * radius,
                y: point.y + (next.y - point.y) / max(outgoingLength, 1) * radius
            )
            if index == 0 {
                path.move(to: before)
            } else {
                path.line(to: before)
            }
            path.curve(to: after, controlPoint1: point, controlPoint2: point)
        }
        path.close()
        return path
    }

    func contributionMonthLabel(for day: String) -> String {
        guard let date = dayFormatter().date(from: day) else {
            return String(day.dropFirst(5).prefix(2))
        }
        let formatter = DateFormatter()
        formatter.timeZone = appTimeZone()
        switch AppLanguage.current {
        case .english:
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMM"
        case .chinese:
            formatter.locale = Locale(identifier: "zh_Hans_CN")
            formatter.dateFormat = "M月"
        case .japanese:
            formatter.locale = Locale(identifier: "ja_JP")
            formatter.dateFormat = "M月"
        default:
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "MMM"
        }
        return formatter.string(from: date)
    }

    // MARK: - Storage page

}
