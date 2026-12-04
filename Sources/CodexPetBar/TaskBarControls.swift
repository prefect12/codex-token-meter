import Cocoa
import Foundation

enum TaskBarTab: Int, CaseIterable {
    case all
    case running
    case waiting
    case done

    var title: String {
        if TaskBarLocale.isChinese {
            switch self {
            case .all: return "全部"
            case .running: return "运行中"
            case .waiting: return "待输入"
            case .done: return "已完成"
            }
        }
        switch self {
        case .all: return "All"
        case .running: return "Running"
        case .waiting: return "Waiting"
        case .done: return "Done"
        }
    }

    func matches(_ status: ThreadRunStatus) -> Bool {
        switch self {
        case .all: return true
        case .running: return status == .running
        case .waiting: return status == .waiting
        case .done: return status == .unread
        }
    }

    var emptyMessage: String {
        if TaskBarLocale.isChinese {
            switch self {
            case .all: return "暂无活跃的 Codex、Gemini、Claude 或 OpenCode 任务"
            case .running: return "当前没有运行中的任务"
            case .waiting: return "当前没有等待你输入的任务"
            case .done: return "暂无已完成待查看的任务"
            }
        }
        switch self {
        case .all: return "No active Codex, Gemini, Claude, or OpenCode tasks"
        case .running: return "Nothing running right now"
        case .waiting: return "Nothing waiting on you"
        case .done: return "No finished tasks to review"
        }
    }
}

/// The three user-facing status groups shown in the list. A `.stale` task remains
/// visible in All so it can be inspected, but is never presented as running.
/// Their relative order in the "All" tab is user-configurable (drag-to-reorder in
/// settings).
enum TaskStatusGroup: String, CaseIterable {
    case running
    case waiting
    case done

    /// Preserves the historical "All" ordering: waiting, then done, then running.
    static let defaultOrder: [TaskStatusGroup] = [.waiting, .done, .running]

    static func group(for status: ThreadRunStatus) -> TaskStatusGroup {
        switch status {
        case .running: return .running
        case .stale: return .done
        case .waiting: return .waiting
        case .unread: return .done
        }
    }

    var badge: String {
        switch self {
        case .running: return "RUN"
        case .waiting: return "WAIT"
        case .done: return "DONE"
        }
    }

    var displayName: String {
        switch self {
        case .running: return "运行中"
        case .waiting: return "待输入"
        case .done: return "已完成"
        }
    }

    var accentColor: NSColor {
        switch self {
        case .running: return statusAccentColor(.running)
        case .waiting: return statusAccentColor(.waiting)
        case .done: return statusAccentColor(.unread)
        }
    }
}

/// App-style rounded icon drawn to echo a checklist, matching the AI Token Meter product family.
final class TaskBarAppIconView: NSView {
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let rect = bounds
        let radius = rect.width * 0.28
        let background = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        if let gradient = NSGradient(
            starting: NSColor(calibratedRed: 0.26, green: 0.45, blue: 0.98, alpha: 1.0),
            ending: NSColor(calibratedRed: 0.14, green: 0.76, blue: 0.72, alpha: 1.0)
        ) {
            gradient.draw(in: background, angle: -45)
        } else {
            taskBarWarmAccent.setFill()
            background.fill()
        }
        NSColor.white.withAlphaComponent(0.18).setStroke()
        let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        border.lineWidth = 1
        border.stroke()

        let bulletColors = [
            NSColor.white.withAlphaComponent(0.96),
            NSColor(calibratedRed: 0.72, green: 0.98, blue: 0.92, alpha: 0.96),
            NSColor.white.withAlphaComponent(0.86)
        ]
        let leftX = rect.width * 0.23
        let lineX = rect.width * 0.43
        let lineRight = rect.width * 0.78
        let bulletSize = rect.width * 0.135
        let lineHeight = rect.width * 0.088
        let rowSpacing = rect.height * 0.215
        let firstY = rect.height * 0.30
        for index in 0..<3 {
            let centerY = firstY + CGFloat(index) * rowSpacing
            let bulletRect = NSRect(x: leftX, y: centerY - bulletSize / 2, width: bulletSize, height: bulletSize)
            bulletColors[index].setFill()
            NSBezierPath(roundedRect: bulletRect, xRadius: bulletSize * 0.34, yRadius: bulletSize * 0.34).fill()
            let lineRect = NSRect(x: lineX, y: centerY - lineHeight / 2, width: lineRight - lineX, height: lineHeight)
            NSColor.white.withAlphaComponent(index == 0 ? 0.90 : 0.68).setFill()
            NSBezierPath(roundedRect: lineRect, xRadius: lineHeight / 2, yRadius: lineHeight / 2).fill()
        }
    }
}

extension TaskBarTab {
    var symbolName: String {
        switch self {
        case .all: return "list.bullet"
        case .running: return "play.circle.fill"
        case .waiting: return "clock.fill"
        case .done: return "checkmark.circle.fill"
        }
    }

    var tintColor: NSColor {
        switch self {
        case .all: return NSColor(calibratedWhite: 0.85, alpha: 1)
        case .running: return statusAccentColor(.running)
        case .waiting: return statusAccentColor(.waiting)
        case .done: return statusAccentColor(.unread)
        }
    }
}

/// Compact header status pill such as "运行中 2": subtle tinted surface when active,
/// generous internal padding so text never clips on the trailing edge.
final class CountChipView: NSView {
    private let dotView = NSView()
    private let titleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")
    private let accentColor: NSColor
    private let count: Int
    private let showsDot: Bool
    private let onClick: (() -> Void)?

    init(title: String, count: Int, color: NSColor, showsDot: Bool, onClick: (() -> Void)? = nil) {
        self.accentColor = color
        self.count = count
        self.showsDot = showsDot
        self.onClick = onClick
        super.init(frame: .zero)
        wantsLayer = true

        if showsDot {
            dotView.wantsLayer = true
            dotView.layer?.backgroundColor = (count > 0 ? color : color.withAlphaComponent(0.45)).cgColor
            dotView.layer?.cornerRadius = 3
            addSubview(dotView)
            if count > 0 {
                TaskBarMotion.startLivePulse(on: dotView)
            }
        }

        titleLabel.stringValue = title
        titleLabel.font = .systemFont(ofSize: 11, weight: .medium)
        titleLabel.textColor = count > 0 ? NSColor.white.withAlphaComponent(0.86) : NSColor.white.withAlphaComponent(0.46)
        titleLabel.lineBreakMode = .byClipping
        addSubview(titleLabel)

        countLabel.stringValue = "\(count)"
        countLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .bold)
        countLabel.textColor = count > 0 ? color : NSColor.white.withAlphaComponent(0.36)
        countLabel.lineBreakMode = .byClipping
        addSubview(countLabel)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func textWidth(_ field: NSTextField) -> CGFloat {
        let font = field.font ?? NSFont.systemFont(ofSize: 11)
        // NSTextField cells reserve ~2pt horizontal inset per side; add 4pt so the last glyph never clips.
        return ceil((field.stringValue as NSString).size(withAttributes: [.font: font]).width) + 4
    }

    var preferredWidth: CGFloat {
        let dotWidth: CGFloat = showsDot ? 6 + 5 : 0
        return 10 + dotWidth + textWidth(titleLabel) + 3 + textWidth(countLabel) + 10
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: bounds.height / 2, yRadius: bounds.height / 2)
        if count > 0 {
            accentColor.withAlphaComponent(0.13).setFill()
            path.fill()
            accentColor.withAlphaComponent(0.30).setStroke()
        } else {
            NSColor.white.withAlphaComponent(0.035).setFill()
            path.fill()
            NSColor.white.withAlphaComponent(0.08).setStroke()
        }
        path.lineWidth = 1
        path.stroke()
    }

    override func layout() {
        super.layout()
        let midY = bounds.midY
        var x: CGFloat = 10
        if showsDot {
            dotView.frame = NSRect(x: x, y: midY - 3, width: 6, height: 6)
            x += 6 + 5
        }
        let titleW = textWidth(titleLabel)
        titleLabel.frame = NSRect(x: x, y: midY - 8, width: titleW, height: 16)
        x += titleW + 3
        let countW = textWidth(countLabel)
        countLabel.frame = NSRect(x: x, y: midY - 8, width: countW, height: 16)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        guard bounds.contains(point) else { return }
        onClick?()
    }
}

final class PanelHeaderView: NSView {
    private let iconView = TaskBarAppIconView()
    private let titleLabel = NSTextField(labelWithString: TaskBarBuild.displayName)
    private let eyebrowLabel = NSTextField(labelWithString: TaskBarBuild.liveWorkspaceLabel)
    private let summaryLabel = NSTextField(labelWithString: "")
    private var chips: [CountChipView] = []
    var onSelectTab: ((TaskBarTab) -> Void)?

    init(runningCount: Int, waitingCount: Int, unreadCount: Int, onSelectTab: ((TaskBarTab) -> Void)? = nil) {
        self.onSelectTab = onSelectTab
        let classic = TaskBarBuild.isClassicPage
        super.init(frame: NSRect(x: 0, y: 0, width: menuPanelWidth, height: classic ? 56 : 74))
        wantsLayer = true

        addSubview(iconView)

        eyebrowLabel.isHidden = classic
        eyebrowLabel.font = .monospacedSystemFont(ofSize: 9.5, weight: .bold)
        eyebrowLabel.textColor = taskBarWarmAccent
        eyebrowLabel.lineBreakMode = .byClipping
        addSubview(eyebrowLabel)

        titleLabel.stringValue = TaskBarBuild.displayName
        titleLabel.font = .systemFont(ofSize: classic ? 14.5 : 17, weight: .bold)
        titleLabel.textColor = NSColor.white.withAlphaComponent(0.96)
        titleLabel.lineBreakMode = .byTruncatingTail
        addSubview(titleLabel)

        summaryLabel.isHidden = classic
        summaryLabel.stringValue = PanelHeaderView.activitySummary(
            runningCount: runningCount,
            waitingCount: waitingCount,
            unreadCount: unreadCount
        )
        summaryLabel.font = .systemFont(ofSize: 10.5, weight: .medium)
        summaryLabel.textColor = NSColor.white.withAlphaComponent(0.50)
        summaryLabel.alignment = .right
        summaryLabel.lineBreakMode = .byTruncatingTail
        addSubview(summaryLabel)

        let zh = TaskBarLocale.isChinese
        chips = [
            CountChipView(
                title: zh ? "运行" : "Running",
                count: runningCount,
                color: statusAccentColor(.running),
                showsDot: true,
                onClick: { [weak self] in self?.onSelectTab?(.running) }
            ),
            CountChipView(
                title: zh ? "等待" : "Waiting",
                count: waitingCount,
                color: statusAccentColor(.waiting),
                showsDot: false,
                onClick: { [weak self] in self?.onSelectTab?(.waiting) }
            ),
            CountChipView(
                title: zh ? "完成" : "Done",
                count: unreadCount,
                color: statusAccentColor(.unread),
                showsDot: false,
                onClick: { [weak self] in self?.onSelectTab?(.done) }
            )
        ]
        chips.forEach { addSubview($0) }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private static func activitySummary(runningCount: Int, waitingCount: Int, unreadCount: Int) -> String {
        let zh = TaskBarLocale.isChinese
        if runningCount == 0 && waitingCount == 0 && unreadCount == 0 {
            return zh ? "全部已处理" : "All caught up"
        }
        var parts: [String] = []
        if runningCount > 0 { parts.append(zh ? "\(runningCount) 运行中" : "\(runningCount) running") }
        if waitingCount > 0 { parts.append(zh ? "\(waitingCount) 待输入" : "\(waitingCount) waiting") }
        if unreadCount > 0 { parts.append(zh ? "\(unreadCount) 已完成" : "\(unreadCount) done") }
        return parts.joined(separator: " · ")
    }

    override func layout() {
        super.layout()
        let classic = TaskBarBuild.isClassicPage
        let iconSize: CGFloat = classic ? 26 : 36
        iconView.frame = classic
            ? NSRect(x: 16, y: (bounds.height - iconSize) / 2, width: iconSize, height: iconSize)
            : NSRect(x: 18, y: 19, width: iconSize, height: iconSize)

        let chipHeight: CGFloat = 24
        let spacing: CGFloat = 6
        var rightEdge = bounds.maxX - 16
        for chip in chips.reversed() {
            let width = chip.preferredWidth
            chip.frame = NSRect(x: rightEdge - width, y: classic ? (bounds.height - chipHeight) / 2 : 26, width: width, height: chipHeight)
            rightEdge -= (width + spacing)
        }

        let titleX = iconView.frame.maxX + 10
        let chipsLeft = chips.first?.frame.minX ?? bounds.maxX
        eyebrowLabel.frame = NSRect(x: titleX, y: 17, width: 160, height: 13)
        titleLabel.frame = classic
            ? NSRect(x: titleX, y: (bounds.height - 20) / 2 - 0.5, width: max(0, chipsLeft - 10 - titleX), height: 20)
            : NSRect(x: titleX, y: 31, width: 130, height: 22)
        summaryLabel.frame = NSRect(x: titleX + 136, y: 47, width: max(0, chipsLeft - 10 - (titleX + 136)), height: 14)
    }
}

/// Segmented control with icons (全部 / 运行中 / 待输入 / 已完成) inspired by Raycast & Linear.
final class TaskBarTabsView: NSView {
    private let tabs: [TaskBarTab]
    private var selectedIndex: Int
    var onSelect: (TaskBarTab) -> Void
    private let selectionHighlight = NSView()
    private var iconViews: [NSImageView] = []
    private var labelViews: [NSTextField] = []

    init(tabs: [TaskBarTab], selected: TaskBarTab, allTaskCount: Int, onSelect: @escaping (TaskBarTab) -> Void) {
        self.tabs = tabs
        self.selectedIndex = tabs.firstIndex(of: selected) ?? 0
        self.onSelect = onSelect
        super.init(frame: NSRect(x: 0, y: 0, width: menuPanelWidth, height: 46))
        wantsLayer = true

        selectionHighlight.wantsLayer = true
        selectionHighlight.layer?.cornerRadius = 7.5
        selectionHighlight.layer?.backgroundColor = taskBarSegmentActive.cgColor
        selectionHighlight.layer?.borderWidth = 1
        selectionHighlight.layer?.borderColor = NSColor.white.withAlphaComponent(0.14).cgColor
        addSubview(selectionHighlight)

        for (index, tab) in tabs.enumerated() {
            let isSelected = index == selectedIndex
            let icon = NSImageView()
            let config = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
            icon.image = NSImage(systemSymbolName: tab.symbolName, accessibilityDescription: tab.title)?
                .withSymbolConfiguration(config)
            icon.contentTintColor = isSelected ? tab.tintColor : tab.tintColor.withAlphaComponent(0.76)
            icon.imageScaling = .scaleProportionallyDown
            addSubview(icon)
            iconViews.append(icon)

            let labelText = tab == .all ? "\(tab.title) \(allTaskCount)" : tab.title
            let label = NSTextField(labelWithString: labelText)
            label.font = .systemFont(ofSize: 11.5, weight: isSelected ? .semibold : .medium)
            label.textColor = isSelected ? .white : NSColor.white.withAlphaComponent(0.56)
            label.lineBreakMode = .byClipping
            label.setAccessibilityLabel(tab == .all ? "\(tab.title), \(allTaskCount)" : tab.title)
            addSubview(label)
            labelViews.append(label)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private var containerRect: NSRect {
        NSRect(x: 14, y: 6, width: bounds.width - 28, height: 34)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let container = containerRect
        taskBarSegmentBackground.setFill()
        NSBezierPath(roundedRect: container, xRadius: 10, yRadius: 10).fill()
        NSColor.white.withAlphaComponent(0.08).setStroke()
        let border = NSBezierPath(roundedRect: container.insetBy(dx: 0.5, dy: 0.5), xRadius: 10, yRadius: 10)
        border.lineWidth = 1
        border.stroke()
    }

    private func labelWidth(_ field: NSTextField) -> CGFloat {
        let font = field.font ?? NSFont.systemFont(ofSize: 11.5)
        return ceil((field.stringValue as NSString).size(withAttributes: [.font: font]).width) + 4
    }

    override func layout() {
        super.layout()
        let container = containerRect
        let segmentWidth = container.width / CGFloat(tabs.count)
        selectionHighlight.frame = selectionFrame(in: container, segmentWidth: segmentWidth)
        let iconWidth: CGFloat = 13
        let gap: CGFloat = 5
        for index in tabs.indices {
            let cell = NSRect(
                x: container.minX + CGFloat(index) * segmentWidth,
                y: container.minY,
                width: segmentWidth,
                height: container.height
            )
            let label = labelViews[index]
            let icon = iconViews[index]
            let width = labelWidth(label)
            let groupWidth = iconWidth + gap + width
            let startX = cell.midX - groupWidth / 2
            icon.frame = NSRect(x: startX, y: cell.midY - 6.5, width: iconWidth, height: 13)
            label.frame = NSRect(x: startX + iconWidth + gap, y: cell.midY - 8, width: width, height: 16)
        }
    }

    func selectExternally(_ tab: TaskBarTab) {
        guard let index = tabs.firstIndex(of: tab), index != selectedIndex else { return }
        applySelection(index: index, animated: true, notify: true)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        let container = containerRect
        guard container.insetBy(dx: 0, dy: -6).contains(point) else { return }
        let segmentWidth = container.width / CGFloat(tabs.count)
        let index = min(tabs.count - 1, max(0, Int((point.x - container.minX) / segmentWidth)))
        guard index != selectedIndex else { return }
        applySelection(index: index, animated: true, notify: true)
    }

    private func applySelection(index: Int, animated: Bool, notify: Bool) {
        let previousFrame = selectionHighlight.frame
        selectedIndex = index
        for (labelIndex, label) in labelViews.enumerated() {
            let selected = labelIndex == selectedIndex
            label.font = .systemFont(ofSize: 11.5, weight: selected ? .semibold : .medium)
            label.textColor = selected ? .white : NSColor.white.withAlphaComponent(0.56)
            iconViews[labelIndex].contentTintColor = selected
                ? tabs[labelIndex].tintColor
                : tabs[labelIndex].tintColor.withAlphaComponent(0.76)
        }
        needsDisplay = true
        needsLayout = true
        layoutSubtreeIfNeeded()
        let nextFrame = selectionHighlight.frame
        if animated {
            selectionHighlight.frame = previousFrame
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.22
                context.timingFunction = CAMediaTimingFunction(controlPoints: 0.16, 1, 0.30, 1)
                selectionHighlight.animator().frame = nextFrame
            }
        } else {
            selectionHighlight.frame = nextFrame
        }
        if notify {
            onSelect(tabs[index])
        }
    }

    private func selectionFrame(in container: NSRect, segmentWidth: CGFloat) -> NSRect {
        NSRect(
            x: container.minX + CGFloat(selectedIndex) * segmentWidth,
            y: container.minY,
            width: segmentWidth,
            height: container.height
        ).insetBy(dx: 3, dy: 3)
    }
}

final class EmptyStateView: NSView {
    private let iconView = NSImageView()
    private let label = NSTextField(labelWithString: "")

    init(message: String = "") {
        super.init(frame: NSRect(x: 0, y: 0, width: menuPanelWidth, height: taskBarEmptyStateHeight))
        let config = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        iconView.image = NSImage(systemSymbolName: "checkmark.seal", accessibilityDescription: nil)?
            .withSymbolConfiguration(config)
        iconView.contentTintColor = NSColor.white.withAlphaComponent(0.32)
        iconView.imageScaling = .scaleProportionallyDown
        addSubview(iconView)

        label.stringValue = message
        label.font = .systemFont(ofSize: 12, weight: .medium)
        label.textColor = NSColor.white.withAlphaComponent(0.50)
        label.alignment = .center
        label.lineBreakMode = .byWordWrapping
        label.maximumNumberOfLines = 2
        addSubview(label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }

    override func layout() {
        super.layout()
        iconView.frame = NSRect(x: (bounds.width - 24) / 2, y: bounds.midY - 24, width: 24, height: 22)
        label.frame = NSRect(x: 28, y: bounds.midY + 6, width: bounds.width - 56, height: 34)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let card = NSBezierPath(roundedRect: bounds.insetBy(dx: 14, dy: 10), xRadius: 12, yRadius: 12)
        taskBarCardBackground.withAlphaComponent(0.55).setFill()
        card.fill()
        taskBarCardBorder.setStroke()
        card.lineWidth = 1
        card.stroke()
    }
}
