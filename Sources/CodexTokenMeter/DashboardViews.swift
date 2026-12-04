import Cocoa
import Foundation
import ServiceManagement
import UserNotifications

// MARK: - Dashboard Views

final class RingView: NSView {
    var percent: Double = 0 { didSet { needsDisplay = true } }
    var title: String = "" { didSet { needsDisplay = true } }
    var subtitle: String = "" { didSet { needsDisplay = true } }
    var color: NSColor = NSColor.systemGreen { didSet { needsDisplay = true } }
    fileprivate var tooltipHeader: String? {
        didSet { updateTooltip() }
    }
    fileprivate var dataUpdatedTooltip: String? {
        didSet { updateTooltip() }
    }
    fileprivate var resetTooltip: String? {
        didSet { updateTooltip() }
    }
    fileprivate var remainingComparison: RingRemainingComparison? {
        didSet {
            needsDisplay = true
            updateTooltip()
        }
    }

    override var isFlipped: Bool { true }
    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .staticText }
    override func accessibilityLabel() -> String? { title }
    override func accessibilityValue() -> Any? {
        "\(Int(round(percent)))%, \(subtitle)"
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let bounds = self.bounds.insetBy(dx: 8, dy: 8)
        let labelReserve: CGFloat = 20
        let diameter = min(bounds.width, bounds.height - labelReserve)
        let rect = NSRect(x: bounds.midX - diameter / 2, y: bounds.minY, width: diameter, height: diameter)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = diameter / 2 - 8
        let lineWidth: CGFloat = 8
        let start = -CGFloat.pi * 0.82
        let end = CGFloat.pi * 0.82

        drawArc(center: center, radius: radius, lineWidth: lineWidth, start: start, end: end, percent: 100, color: NSColor.white.withAlphaComponent(0.10))
        drawArc(center: center, radius: radius, lineWidth: lineWidth, start: start, end: end, percent: percent, color: color)

        if let remainingComparison {
            drawRemainingComparison(
                remainingComparison,
                center: center,
                radius: radius,
                lineWidth: lineWidth,
                start: start,
                end: end
            )
        } else {
            let pText = percent < 0 ? "--" : "\(Int(round(percent)))%"
            drawCenteredAt(pText, center: center, font: meterNumberFont(ofSize: 23), color: .white)
        }
        drawCentered(title, rect: NSRect(x: bounds.minX, y: rect.maxY + 2, width: bounds.width, height: 18), font: .systemFont(ofSize: 13, weight: .semibold), color: NSColor.white.withAlphaComponent(0.86))
        drawCentered(subtitle, rect: NSRect(x: bounds.minX, y: rect.maxY + 20, width: bounds.width, height: 16), font: .systemFont(ofSize: 11, weight: .medium), color: NSColor.white.withAlphaComponent(0.45))
    }

    private func drawArc(center: CGPoint, radius: CGFloat, lineWidth: CGFloat, start: CGFloat, end: CGFloat, percent: Double, color: NSColor) {
        let clamped = max(0, min(100, percent)) / 100
        let path = NSBezierPath()
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        color.setStroke()
        path.appendArc(
            withCenter: center,
            radius: radius,
            startAngle: start * 180 / .pi,
            endAngle: (start + (end - start) * CGFloat(clamped)) * 180 / .pi,
            clockwise: false
        )
        path.stroke()
    }

    private func drawRemainingComparison(
        _ comparison: RingRemainingComparison,
        center: CGPoint,
        radius: CGFloat,
        lineWidth: CGFloat,
        start: CGFloat,
        end: CGFloat
    ) {
        let markerColor = expectedRemainingMarkerColor(
            expected: comparison.expectedRemainingPercent,
            actual: comparison.actualRemainingPercent
        )
        drawExpectedRemainingMarker(
            percent: comparison.expectedRemainingPercent,
            center: center,
            radius: radius,
            lineWidth: lineWidth,
            start: start,
            end: end,
            color: markerColor
        )
        drawComparisonValue(
            value: "\(Int(round(comparison.actualRemainingPercent)))%",
            center: center,
            fontSize: 23,
            maxWidth: 76,
            valueColor: .white
        )
    }

    private func drawExpectedRemainingMarker(percent: Double, center: CGPoint, radius: CGFloat, lineWidth: CGFloat, start: CGFloat, end: CGFloat, color: NSColor) {
        let clamped = max(0, min(100, percent)) / 100
        let angle = start + (end - start) * CGFloat(clamped)
        let markerLineWidth = max(2.4, lineWidth * 0.32)
        let markerCenter = CGPoint(
            x: center.x + cos(angle) * radius,
            y: center.y + sin(angle) * radius
        )
        let radial = CGPoint(x: cos(angle), y: sin(angle))
        let markerLength = max(15, lineWidth * 1.9)
        let halfLength = markerLength / 2
        let startPoint = CGPoint(
            x: markerCenter.x - radial.x * halfLength,
            y: markerCenter.y - radial.y * halfLength
        )
        let endPoint = CGPoint(
            x: markerCenter.x + radial.x * halfLength,
            y: markerCenter.y + radial.y * halfLength
        )

        let marker = NSBezierPath()
        marker.lineWidth = markerLineWidth
        marker.lineCapStyle = .round
        marker.move(to: startPoint)
        marker.line(to: endPoint)
        color.setStroke()
        marker.stroke()
    }

    private func expectedRemainingMarkerColor(expected: Double, actual: Double) -> NSColor {
        if actual >= expected {
            return NSColor(calibratedRed: 0.56, green: 1.0, blue: 0.16, alpha: 0.98)
        }
        return NSColor.systemYellow.withAlphaComponent(0.98)
    }

    private func drawComparisonValue(value: String, center: CGPoint, fontSize: CGFloat, maxWidth: CGFloat, valueColor: NSColor) {
        var valueFontSize = fontSize
        var valueFont = meterNumberFont(ofSize: valueFontSize)
        var valueAttributes: [NSAttributedString.Key: Any] = [
            .font: valueFont,
            .foregroundColor: valueColor
        ]
        var valueSize = (value as NSString).size(withAttributes: valueAttributes)
        while valueSize.width > maxWidth, valueFontSize > 12 {
            valueFontSize -= 0.5
            valueFont = meterNumberFont(ofSize: valueFontSize)
            valueAttributes = [.font: valueFont, .foregroundColor: valueColor]
            valueSize = (value as NSString).size(withAttributes: valueAttributes)
        }
        let rowHeight = valueSize.height
        let valueY = center.y - ceil(valueSize.height) / 2 - 0.5
        (value as NSString).draw(
            in: NSRect(x: center.x - ceil(valueSize.width) / 2, y: valueY, width: ceil(valueSize.width), height: ceil(rowHeight)),
            withAttributes: valueAttributes
        )
    }

    private func updateTooltip() {
        guard tooltipHeader != nil || remainingComparison != nil || resetTooltip != nil || dataUpdatedTooltip != nil else {
            toolTip = nil
            return
        }
        var lines: [String] = []
        if let tooltipHeader {
            lines.append(tooltipHeader)
        }
        if percent >= 0 {
            lines.append("圈内数字：实际剩余 \(Int(round(percent)))%")
        }
        if let comparison = remainingComparison {
            let statusText: String
            switch comparison.status {
            case .ahead:
                statusText = "实际剩余低于预计，用得偏快"
            case .behind:
                statusText = "实际剩余高于预计，用得较少"
            }
            lines.append("彩色标记：预计剩余 \(Int(round(comparison.expectedRemainingPercent)))%")
            lines.append(statusText)
        }
        if let resetTooltip {
            lines.append("重置：\(resetTooltip)")
        }
        if let dataUpdatedTooltip {
            lines.append("数据更新：\(dataUpdatedTooltip)")
        }
        toolTip = lines.joined(separator: "\n")
    }

    private func meterNumberFont(ofSize size: CGFloat) -> NSFont {
        for name in ["DIN Alternate", "DIN Condensed", "Avenir Next Condensed Heavy", "Menlo-Bold"] {
            if let font = NSFont(name: name, size: size) {
                return font
            }
        }
        return .monospacedDigitSystemFont(ofSize: size, weight: .bold)
    }

    private func drawCenteredAt(_ text: String, center: CGPoint, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        let size = (text as NSString).size(withAttributes: attributes)
        let rect = NSRect(
            x: center.x - size.width / 2,
            y: center.y - size.height / 2 - 1,
            width: size.width,
            height: size.height
        )
        (text as NSString).draw(in: rect, withAttributes: attributes)
    }

    private func drawCentered(_ text: String, rect: NSRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color, .paragraphStyle: paragraph]
        let size = (text as NSString).size(withAttributes: attributes)
        let textRect = NSRect(
            x: rect.minX,
            y: rect.midY - ceil(size.height) / 2,
            width: rect.width,
            height: ceil(size.height)
        )
        (text as NSString).draw(in: textRect, withAttributes: attributes)
    }
}

final class QuotaBulletView: NSView {
    var actualRemainingPercent: Double = 0 { didSet { needsDisplay = true } }
    var title: String = "" { didSet { needsDisplay = true } }
    var subtitle: String = "" { didSet { needsDisplay = true } }
    var color: NSColor = NSColor.systemGreen { didSet { needsDisplay = true } }
    fileprivate var tooltipHeader: String? {
        didSet { updateTooltip() }
    }
    fileprivate var dataUpdatedTooltip: String? {
        didSet { updateTooltip() }
    }
    fileprivate var resetTooltip: String? {
        didSet { updateTooltip() }
    }
    fileprivate var remainingComparison: RingRemainingComparison? {
        didSet {
            needsDisplay = true
            updateTooltip()
        }
    }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let bounds = self.bounds.insetBy(dx: 2, dy: 2)
        let valueFont = meterNumberFont(ofSize: 16)
        let value = actualRemainingPercent < 0 ? "--" : "\(Int(round(actualRemainingPercent)))%"
        let valueWidth = max(48, measuredTextWidth(value, font: valueFont) + 4)
        let titleFont = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let titleWidth = min(bounds.width - valueWidth - 16, measuredTextWidth(title, font: titleFont) + 2)
        drawText(title, rect: NSRect(x: bounds.minX, y: bounds.minY + 1, width: titleWidth, height: 16), font: titleFont, color: NSColor.white.withAlphaComponent(0.86))
        drawText(subtitle, rect: NSRect(x: bounds.minX + titleWidth + 7, y: bounds.minY + 1, width: max(0, bounds.width - titleWidth - valueWidth - 18), height: 16), font: .systemFont(ofSize: 11, weight: .medium), color: NSColor.white.withAlphaComponent(0.42))
        drawRight(value, rect: NSRect(x: bounds.maxX - valueWidth, y: bounds.minY - 2, width: valueWidth, height: 20), font: valueFont, color: color.withAlphaComponent(0.96))

        let bar = NSRect(x: bounds.minX, y: bounds.minY + 24, width: bounds.width, height: 10)
        drawTrack(in: bar)

        let actualRatio = CGFloat(max(0, min(100, actualRemainingPercent)) / 100)
        let fillWidth = max(actualRatio <= 0 ? 0 : 4, bar.width * actualRatio)
        if fillWidth > 0 {
            let fill = NSRect(x: bar.minX, y: bar.minY, width: min(bar.width, fillWidth), height: bar.height)
            color.withAlphaComponent(0.86).setFill()
            NSBezierPath(roundedRect: fill, xRadius: 5, yRadius: 5).fill()
        }

        if let comparison = remainingComparison {
            drawExpectedMarker(comparison: comparison, bar: bar)
        }
    }

    private func drawTrack(in rect: NSRect) {
        NSColor.white.withAlphaComponent(0.11).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 5, yRadius: 5).fill()
        NSColor.white.withAlphaComponent(0.05).setStroke()
        NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 5, yRadius: 5).stroke()
    }

    private func drawExpectedMarker(comparison: RingRemainingComparison, bar: NSRect) {
        let expected = max(0, min(100, comparison.expectedRemainingPercent))
        let x = bar.minX + bar.width * CGFloat(expected / 100)
        let markerColor = expectedRemainingMarkerColor(
            expected: comparison.expectedRemainingPercent,
            actual: comparison.actualRemainingPercent
        )
        let markerRect = NSRect(x: x - 1.5, y: bar.minY - 5, width: 3, height: bar.height + 10)
        markerColor.setFill()
        NSBezierPath(roundedRect: markerRect, xRadius: 2, yRadius: 2).fill()
    }

    private func updateTooltip() {
        guard tooltipHeader != nil || remainingComparison != nil || resetTooltip != nil || dataUpdatedTooltip != nil else {
            toolTip = nil
            return
        }
        var lines: [String] = []
        if let tooltipHeader {
            lines.append(tooltipHeader)
        }
        if actualRemainingPercent >= 0 {
            lines.append("填充条：实际剩余 \(Int(round(actualRemainingPercent)))%")
        }
        if let comparison = remainingComparison {
            let statusText: String
            switch comparison.status {
            case .ahead:
                statusText = "实际剩余低于预计，用得偏快"
            case .behind:
                statusText = "实际剩余高于预计，用得较少"
            }
            lines.append("竖标线：预计剩余 \(Int(round(comparison.expectedRemainingPercent)))%")
            lines.append(statusText)
        }
        if let resetTooltip {
            lines.append("重置：\(resetTooltip)")
        }
        if let dataUpdatedTooltip {
            lines.append("数据更新：\(dataUpdatedTooltip)")
        }
        toolTip = lines.joined(separator: "\n")
    }

    private func expectedRemainingMarkerColor(expected: Double, actual: Double) -> NSColor {
        if actual >= expected {
            return NSColor(calibratedRed: 0.56, green: 1.0, blue: 0.16, alpha: 0.98)
        }
        return NSColor.systemYellow.withAlphaComponent(0.98)
    }

    private func meterNumberFont(ofSize size: CGFloat) -> NSFont {
        for name in ["DIN Alternate", "DIN Condensed", "Avenir Next Condensed Heavy", "Menlo-Bold"] {
            if let font = NSFont(name: name, size: size) {
                return font
            }
        }
        return .monospacedDigitSystemFont(ofSize: size, weight: .bold)
    }

    private func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor) {
        (text as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color])
    }

    private func drawRight(_ text: String, rect: NSRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .right
        (text as NSString).draw(in: rect, withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
    }

    private func measuredTextWidth(_ text: String, font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }
}

final class UsageChartView: NSView {
    var selectedWindow: WindowOption = .week { didSet { needsDisplay = true } }
    var days: [DayUsage] = [] { didSet { hoveredIndex = nil; needsDisplay = true } }
    var hours: [HourUsage] = [] { didSet { hoveredIndex = nil; needsDisplay = true } }
    var codexDays: [DayUsage] = [] { didSet { needsDisplay = true } }
    var codexHours: [HourUsage] = [] { didSet { needsDisplay = true } }
    var geminiDays: [DayUsage] = [] { didSet { needsDisplay = true } }
    var geminiHours: [HourUsage] = [] { didSet { needsDisplay = true } }
    var claudeDays: [DayUsage] = [] { didSet { needsDisplay = true } }
    var claudeHours: [HourUsage] = [] { didSet { needsDisplay = true } }
    var apiDays: [DayUsage] = [] { didSet { needsDisplay = true } }
    var apiHours: [HourUsage] = [] { didSet { needsDisplay = true } }
    var scannedAt: Date? { didSet { hoveredIndex = nil; needsDisplay = true } }
    var weeklyQuotaUsedPercent: Double? { didSet { needsDisplay = true } }
    var weeklyQuotaReferenceTotal: Int64? { didSet { needsDisplay = true } }
    var costEstimator: CostEstimator? { didSet { needsDisplay = true } }
    var costSource: QuotaViewOption = .all { didSet { needsDisplay = true } }
    var apiEstimate: APICostEstimate? { didSet { needsDisplay = true } }
    private var hoveredIndex: Int?
    private var hoverPoint: CGPoint?

    private struct TooltipLine {
        let text: String
        let color: NSColor
        let isTitle: Bool
    }

    override var isFlipped: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if selectedWindow == .day {
            updateHourlyHover(at: point)
        } else {
            updateDailyHover(at: point)
        }
    }

    override func mouseExited(with event: NSEvent) {
        hoveredIndex = nil
        hoverPoint = nil
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.white.withAlphaComponent(0.06).setFill()
        bounds.fill()

        if selectedWindow == .day {
            drawHourlyBars()
        } else {
            drawDailyBars()
        }
        drawHoverTooltip()
    }

    private func drawHourlyBars() {
        let series = continuousHours()
        guard !series.isEmpty else { return }
        let plot = bounds.insetBy(dx: 12, dy: 10)
        let labelHeight: CGFloat = 16
        let chart = NSRect(x: plot.minX, y: plot.minY, width: plot.width, height: plot.height - labelHeight)
        let maxTotal = max(series.map { $0.usage.total }.max() ?? 1, 1)
        let gap: CGFloat = 4
        let width = max(4, (chart.width - gap * CGFloat(series.count - 1)) / CGFloat(max(series.count, 1)))

        for (index, hour) in series.enumerated() {
            let x = chart.minX + CGFloat(index) * (width + gap)
            let ratio = CGFloat(Double(hour.usage.total) / Double(maxTotal))
            let height = hour.usage.total > 0 ? max(3, chart.height * ratio) : 2
            let bar = NSRect(x: x, y: chart.maxY - height, width: width, height: height)
            let isHovered = hoveredIndex == index
            (isHovered ? NSColor.systemGreen : NSColor.systemGreen.withAlphaComponent(hour.usage.total > 0 ? 0.78 : 0.20)).setFill()
            NSBezierPath(roundedRect: bar, xRadius: 2.5, yRadius: 2.5).fill()
            if isHovered {
                NSColor.white.withAlphaComponent(0.55).setStroke()
                let outline = NSBezierPath(roundedRect: bar.insetBy(dx: -1, dy: -1), xRadius: 3.5, yRadius: 3.5)
                outline.lineWidth = 1
                outline.stroke()
            }
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = appTimeZone()
        formatter.dateFormat = "HH:mm"
        let labels = [(0, series.first?.hour), (series.count / 2, series.indices.contains(series.count / 2) ? series[series.count / 2].hour : nil), (max(0, series.count - 1), series.last?.hour)]
        for (index, date) in labels {
            guard let date else { continue }
            let x = chart.minX + CGFloat(index) * (width + gap) + width / 2
            drawLabel(formatter.string(from: date), rect: NSRect(x: x - 28, y: plot.maxY - labelHeight + 2, width: 56, height: labelHeight))
        }
    }

    private func drawDailyBars() {
        guard !days.isEmpty else { return }
        let maxTotal: Int64 = max(days.map { $0.usage.total }.max() ?? 1, 1)
        let minNonZero: Int64 = days.map { $0.usage.total }.filter { $0 > 0 }.min() ?? maxTotal
        let gap: CGFloat = days.count > 14 ? 3 : 6
        let labelHeight: CGFloat = 16
        let plot = bounds.insetBy(dx: 10, dy: 8)
        let width = max(3, (plot.width - gap * CGFloat(days.count - 1)) / CGFloat(days.count))
        let labelIndexes = labelIndexesForDailyBars()

        for (index, day) in days.enumerated() {
            let x = plot.minX + CGFloat(index) * (width + gap)
            let ratio = dailyBarRatio(total: day.usage.total, maxTotal: maxTotal, minNonZero: minNonZero)
            let h = max(4, (plot.height - labelHeight) * ratio)
            let bar = NSRect(x: x, y: plot.maxY - labelHeight - h, width: width, height: h)
            let isHovered = hoveredIndex == index
            (isHovered ? NSColor.systemGreen : NSColor.systemGreen.withAlphaComponent(0.78)).setFill()
            NSBezierPath(roundedRect: bar, xRadius: 3, yRadius: 3).fill()
            if isHovered {
                NSColor.white.withAlphaComponent(0.55).setStroke()
                let outline = NSBezierPath(roundedRect: bar.insetBy(dx: -1, dy: -1), xRadius: 4, yRadius: 4)
                outline.lineWidth = 1
                outline.stroke()
            }

            if labelIndexes.contains(index) {
                let label = selectedWindow == .month ? compactDayLabel(day.day) : String(day.day.suffix(5))
                drawLabel(label, rect: NSRect(x: x - 22, y: plot.maxY - labelHeight + 2, width: width + 44, height: labelHeight))
            }
        }
    }

    private func dailyBarRatio(total: Int64, maxTotal: Int64, minNonZero: Int64) -> CGFloat {
        guard total > 0, maxTotal > 0 else { return 0 }
        let linear = Double(total) / Double(maxTotal)
        let needsCompression = selectedWindow == .month && maxTotal / max(minNonZero, 1) > 80
        if needsCompression {
            return CGFloat(pow(linear, 0.35))
        }
        return CGFloat(linear)
    }

    private func updateDailyHover(at point: CGPoint) {
        guard !days.isEmpty else { return clearHoverIfNeeded() }
        let gap: CGFloat = days.count > 14 ? 3 : 6
        let labelHeight: CGFloat = 16
        let plot = bounds.insetBy(dx: 10, dy: 8)
        let width = max(3, (plot.width - gap * CGFloat(days.count - 1)) / CGFloat(days.count))
        let chart = NSRect(x: plot.minX, y: plot.minY, width: plot.width, height: plot.height - labelHeight)
        guard chart.insetBy(dx: -4, dy: 0).contains(point) else { return clearHoverIfNeeded() }

        let raw = Int((point.x - plot.minX) / (width + gap))
        let index = min(max(raw, 0), days.count - 1)
        let x = plot.minX + CGFloat(index) * (width + gap)
        let hitRect = NSRect(x: x - max(4, gap / 2), y: chart.minY, width: width + max(8, gap), height: chart.height)
        if hitRect.contains(point) {
            hoveredIndex = index
            hoverPoint = point
        } else {
            hoveredIndex = nil
            hoverPoint = nil
        }
        needsDisplay = true
    }

    private func updateHourlyHover(at point: CGPoint) {
        let series = continuousHours()
        guard !series.isEmpty else { return clearHoverIfNeeded() }
        let plot = bounds.insetBy(dx: 12, dy: 10)
        let labelHeight: CGFloat = 16
        let chart = NSRect(x: plot.minX, y: plot.minY, width: plot.width, height: plot.height - labelHeight)
        guard chart.insetBy(dx: -4, dy: 0).contains(point) else { return clearHoverIfNeeded() }

        let gap: CGFloat = 4
        let width = max(4, (chart.width - gap * CGFloat(series.count - 1)) / CGFloat(max(series.count, 1)))
        let raw = Int((point.x - chart.minX) / (width + gap))
        let index = min(max(raw, 0), series.count - 1)
        let x = chart.minX + CGFloat(index) * (width + gap)
        let hitRect = NSRect(x: x - max(3, gap / 2), y: chart.minY, width: width + max(6, gap), height: chart.height)
        if hitRect.contains(point) {
            hoveredIndex = index
            hoverPoint = point
        } else {
            hoveredIndex = nil
            hoverPoint = nil
        }
        needsDisplay = true
    }

    private func clearHoverIfNeeded() {
        if hoveredIndex != nil || hoverPoint != nil {
            hoveredIndex = nil
            hoverPoint = nil
            needsDisplay = true
        }
    }

    private func continuousHours() -> [HourUsage] {
        guard selectedWindow == .day else { return hours }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = appTimeZone()
        let reference = scannedAt ?? hours.last?.hour
        guard let reference,
              let last = calendar.dateInterval(of: .hour, for: reference)?.start else { return hours }
        let start = calendar.date(byAdding: .hour, value: -23, to: last) ?? last
        let byHour = Dictionary(uniqueKeysWithValues: hours.map { ($0.hour, $0) })
        return (0..<24).map { offset in
            let date = calendar.date(byAdding: .hour, value: offset, to: start) ?? start
            return byHour[date] ?? HourUsage(hour: date, usage: Usage(), turns: 0)
        }
    }

    private func labelIndexesForDailyBars() -> Set<Int> {
        guard !days.isEmpty else { return [] }
        if selectedWindow == .week {
            return Set(days.indices)
        }
        let count = days.count
        let candidates = [0, count / 4, count / 2, count * 3 / 4, count - 1]
        return Set(candidates.filter { $0 >= 0 && $0 < count })
    }

    private func compactDayLabel(_ day: String) -> String {
        let parts = day.split(separator: "-")
        guard parts.count == 3 else { return day }
        return "\(parts[1])/\(parts[2])"
    }

    private func drawHoverTooltip() {
        guard let hoveredIndex, let hoverPoint else { return }
        let title: String
        let usage: Usage
        let codexUsage: Usage?
        let geminiUsage: Usage?
        let claudeUsage: Usage?
        let apiUsage: Usage?

        if selectedWindow == .day {
            let series = continuousHours()
            guard series.indices.contains(hoveredIndex) else { return }
            let hour = series[hoveredIndex].hour
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = appTimeZone()
            formatter.dateFormat = "MM/dd HH:mm"
            title = formatter.string(from: hour)
            usage = series[hoveredIndex].usage
            codexUsage = usageForHour(hour, in: codexHours)
            geminiUsage = usageForHour(hour, in: geminiHours)
            claudeUsage = usageForHour(hour, in: claudeHours)
            apiUsage = usageForHour(hour, in: apiHours)
        } else {
            guard days.indices.contains(hoveredIndex) else { return }
            title = days[hoveredIndex].day
            usage = days[hoveredIndex].usage
            codexUsage = usageForDay(title, in: codexDays)
            geminiUsage = usageForDay(title, in: geminiDays)
            claudeUsage = usageForDay(title, in: claudeDays)
            apiUsage = usageForDay(title, in: apiDays)
        }

        var lines = [
            TooltipLine(text: title, color: NSColor.white.withAlphaComponent(0.9), isTitle: true)
        ]
        let codexTotal: Int64 = codexUsage?.total ?? 0
        let geminiTotal: Int64 = geminiUsage?.total ?? 0
        let claudeTotal: Int64 = claudeUsage?.total ?? 0
        let apiTotal: Int64 = apiUsage?.total ?? 0
        let combinedPlatformTotal: Int64 = codexTotal + geminiTotal + claudeTotal + apiTotal
        if combinedPlatformTotal > 0 {
            let visible = QuotaViewOption.visiblePlatformCases
            if visible.contains(.codex), let codexUsage {
                lines.append(TooltipLine(text: "Codex      \(compact(codexUsage.total))", color: platformBrandColor(.codex), isTitle: false))
            }
            if visible.contains(.gemini), let geminiUsage {
                lines.append(TooltipLine(text: "Gemini     \(compact(geminiUsage.total))", color: platformBrandColor(.gemini), isTitle: false))
            }
            if visible.contains(.claude), let claudeUsage {
                lines.append(TooltipLine(text: "Claude     \(compact(claudeUsage.total))", color: platformBrandColor(.claude), isTitle: false))
            }
            if visible.contains(.api), let apiUsage {
                lines.append(TooltipLine(text: "API        \(compact(apiUsage.total))", color: platformBrandColor(.api), isTitle: false))
            }
        }
        lines.append(contentsOf: [
            TooltipLine(text: "\(t(.input))       \(compact(usage.input))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false),
            TooltipLine(text: "\(t(.output))      \(compact(usage.output))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false),
            TooltipLine(text: "\(t(.cached))      \(compact(usage.cachedInput))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false),
            TooltipLine(text: "\(t(.fresh))       \(compact(usage.freshInput))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false)
        ])
        if let weeklyQuotaPercent = stableWeeklyQuotaShare(for: usage) ?? weeklyQuotaShare(for: usage) {
            lines.append(TooltipLine(text: "\(t(.weeklyQuotaShare))   \(String(format: "%.1f%%", weeklyQuotaPercent))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false))
        } else if let visibleWeekPercent = visibleWeekShare(for: usage) {
            lines.append(TooltipLine(text: "\(t(.visibleWeekShare)) \(String(format: "%.1f%%", visibleWeekPercent))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false))
        }
        if let costEstimator {
            if selectedWindow == .day {
                lines.append(TooltipLine(text: "\(t(.dayValue))  \(displayMoney(costEstimator.value(for: usage), source: costSource))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false))
            } else {
                lines.append(TooltipLine(text: "\(t(.dayValue))  \(displayMoney(costEstimator.tokenValue(forDayKey: title, usage: usage), source: costSource))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false))
            }
        }
        if let apiEquivalentUSD = apiEquivalentUSD(for: title, usage: usage) {
            lines.append(TooltipLine(text: "\(t(.apiEquivalent))  \(displayAPIMoney(apiEquivalentUSD, source: costSource))", color: NSColor.white.withAlphaComponent(0.62), isTitle: false))
        }

        let width: CGFloat = 256
        let height = CGFloat(18 + lines.count * 16)
        var origin = CGPoint(x: hoverPoint.x + 12, y: hoverPoint.y - height - 8)
        if origin.x + width > bounds.maxX - 8 {
            origin.x = hoverPoint.x - width - 12
        }
        if origin.y < bounds.minY + 8 {
            origin.y = hoverPoint.y + 14
        }
        origin.x = max(bounds.minX + 8, min(origin.x, bounds.maxX - width - 8))
        origin.y = max(bounds.minY + 8, min(origin.y, bounds.maxY - height - 8))

        let rect = NSRect(origin: origin, size: CGSize(width: width, height: height))
        NSColor(calibratedWhite: 0.025, alpha: 0.96).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 8, yRadius: 8).fill()
        NSColor.white.withAlphaComponent(0.16).setStroke()
        let border = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 1
        border.stroke()

        for (index, line) in lines.enumerated() {
            let textRect = NSRect(x: rect.minX + 10, y: rect.minY + 8 + CGFloat(index) * 16, width: rect.width - 20, height: 15)
            (line.text as NSString).draw(
                in: textRect,
                withAttributes: [
                    .font: line.isTitle ? NSFont.systemFont(ofSize: 11, weight: .bold) : NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .medium),
                    .foregroundColor: line.color
                ]
            )
        }
    }

    private func usageForHour(_ hour: Date, in rows: [HourUsage]) -> Usage? {
        rows.first { $0.hour == hour }?.usage ?? Usage()
    }

    private func usageForDay(_ day: String, in rows: [DayUsage]) -> Usage? {
        rows.first { $0.day == day }?.usage ?? Usage()
    }

    private func platformBrandColor(_ target: QuotaViewOption) -> NSColor {
        switch target {
        case .codex:
            return NSColor(calibratedRed: 0.45, green: 0.50, blue: 1.00, alpha: 1.0)
        case .gemini:
            return NSColor(calibratedRed: 0.18, green: 0.83, blue: 0.75, alpha: 1.0)
        case .claude:
            return NSColor(calibratedRed: 0.898, green: 0.420, blue: 0.278, alpha: 1.0)
        case .all:
            return .white
        case .api:
            return NSColor(calibratedRed: 0.42, green: 0.78, blue: 0.96, alpha: 1.0)
        }
    }

    private func weeklyQuotaShare(for usage: Usage) -> Double? {
        guard selectedWindow != .day,
              let weeklyQuotaUsedPercent,
              weeklyQuotaUsedPercent > 0 else {
            return nil
        }
        let referenceTotal = weeklyQuotaReferenceTotal ?? recentWeekTotal()
        guard usage.total > 0, referenceTotal > 0 else { return nil }
        let shareOfVisibleWeek = Double(usage.total) / Double(referenceTotal)
        return shareOfVisibleWeek * weeklyQuotaUsedPercent
    }

    private func stableWeeklyQuotaShare(for usage: Usage) -> Double? {
        guard selectedWindow != .day,
              usage.total > 0,
              let costEstimator else {
            return nil
        }
        return costEstimator.quotaPercent(for: usage)
    }

    private func visibleWeekShare(for usage: Usage) -> Double? {
        guard selectedWindow == .week else { return nil }
        let visibleTotal = days.reduce(Int64(0)) { $0 + $1.usage.total }
        guard usage.total > 0, visibleTotal > 0 else { return nil }
        return Double(usage.total) / Double(visibleTotal) * 100
    }

    private func apiEquivalentUSD(for title: String, usage: Usage) -> Double? {
        guard usage.total > 0 else { return nil }
        if selectedWindow == .day {
            guard let apiEstimate,
                  apiEstimate.hasPricedUsage,
                  apiEstimate.totalTokens > 0 else {
                return nil
            }
            return apiEstimate.usdValue * Double(usage.total) / Double(apiEstimate.totalTokens)
        }
        guard let day = days.first(where: { $0.day == title }) else { return nil }
        let estimate = APICostEstimator.estimate(day: day)
        return estimate.hasPricedUsage ? estimate.usdValue : nil
    }

    private func recentWeekTotal() -> Int64 {
        if selectedWindow == .week {
            return days.reduce(Int64(0)) { $0 + $1.usage.total }
        }
        return days.suffix(7).reduce(Int64(0)) { $0 + $1.usage.total }
    }

    private func drawLabel(_ label: String, rect: NSRect) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        (label as NSString).draw(
            in: rect,
            withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.42), .paragraphStyle: paragraph]
        )
    }
}

final class CodexStatusChipView: NSView {
    var snapshot: CodexServiceStatusSnapshot? { didSet { needsDisplay = true } }

    private let chipFont = NSFont.systemFont(ofSize: 12, weight: .semibold)

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let rect = bounds

        let text = statusText
        let dotColor = statusColor
        dotColor.setFill()
        NSBezierPath(ovalIn: NSRect(x: rect.minX + 4, y: rect.midY - 3, width: 6, height: 6)).fill()
        drawText(
            text,
            rect: NSRect(x: rect.minX + 16, y: rect.minY + 4, width: rect.width - 18, height: rect.height - 8),
            font: chipFont,
            color: NSColor.white.withAlphaComponent(0.82)
        )
    }

    private func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(in: rect, withAttributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ])
    }

    private var statusText: String {
        let label = snapshot.map { localizedCodexStatus($0.overallStatus) } ?? t(.codexStatusUnavailable)
        return "Codex \(label)"
    }

    private var statusColor: NSColor {
        snapshot.map { codexStatusColor($0.overallStatus) } ?? NSColor.white.withAlphaComponent(0.42)
    }

    func preferredWidth(maxWidth: CGFloat) -> CGFloat {
        let textWidth = (statusText as NSString).size(withAttributes: [
            .font: chipFont
        ]).width
        return min(maxWidth, ceil(textWidth) + 22)
    }
}

final class PlatformQuotaOverviewView: NSView {
    var limits: [LiveRateLimit] = [] { didSet { needsDisplay = true } }
    var selectedQuota: QuotaViewOption = .all { didSet { needsDisplay = true } }

    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        let table = bounds.insetBy(dx: 0, dy: 0)
        NSColor.white.withAlphaComponent(0.055).setFill()
        NSBezierPath(roundedRect: table, xRadius: 8, yRadius: 8).fill()
        NSColor.white.withAlphaComponent(0.13).setStroke()
        let border = NSBezierPath(roundedRect: table.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 1
        border.stroke()

        let headerHeight: CGFloat = 34
        let rowHeight = floor((table.height - headerHeight) / 2)
        let columns = columnRects(in: table)
        drawHeader(table: table, columns: columns, height: headerHeight)

        let codexRect = NSRect(x: table.minX, y: table.minY + headerHeight, width: table.width, height: rowHeight)
        let claudeRect = NSRect(x: table.minX, y: codexRect.maxY, width: table.width, height: rowHeight)
        drawRow(
            title: "Codex",
            limitID: QuotaViewOption.codex.liveLimitID,
            accent: NSColor.systemGreen,
            fallback: t(.liveLimitUnavailable),
            rect: codexRect,
            columns: columns
        )
        drawSeparator(y: codexRect.maxY, table: table, alpha: 0.08)
        drawRow(
            title: "Claude",
            limitID: QuotaViewOption.claude.liveLimitID,
            accent: NSColor.systemCyan,
            fallback: t(.claudeStatuslineRequired),
            rect: claudeRect,
            columns: columns
        )
    }

    private struct TableColumns {
        let platform: NSRect
        let primary: NSRect
        let weekly: NSRect
        let reset: NSRect
        let status: NSRect
    }

    private func columnRects(in table: NSRect) -> TableColumns {
        let left = table.minX
        let w = table.width
        let platformW: CGFloat = 76
        let statusW: CGFloat = 52
        let resetW: CGFloat = 76
        let primaryW = floor((w - platformW - statusW - resetW) / 2)
        let weeklyW = w - platformW - statusW - resetW - primaryW
        let fullH = table.height
        let platform = NSRect(x: left, y: table.minY, width: platformW, height: fullH)
        let primary = NSRect(x: platform.maxX, y: table.minY, width: primaryW, height: fullH)
        let weekly = NSRect(x: primary.maxX, y: table.minY, width: weeklyW, height: fullH)
        let reset = NSRect(x: weekly.maxX, y: table.minY, width: resetW, height: fullH)
        let status = NSRect(x: reset.maxX, y: table.minY, width: statusW, height: fullH)
        return TableColumns(platform: platform, primary: primary, weekly: weekly, reset: reset, status: status)
    }

    private func drawHeader(table: NSRect, columns: TableColumns, height: CGFloat) {
        let headerRect = NSRect(x: table.minX, y: table.minY, width: table.width, height: height)
        NSColor.white.withAlphaComponent(0.035).setFill()
        NSBezierPath(roundedRect: headerRect, xRadius: 8, yRadius: 8).fill()
        drawSeparator(y: headerRect.maxY, table: table, alpha: 0.10)
        let color = NSColor.white.withAlphaComponent(0.58)
        drawText("平台", rect: NSRect(x: columns.platform.minX + 10, y: table.minY + 9, width: columns.platform.width - 20, height: 18), font: .systemFont(ofSize: 11, weight: .semibold), color: color)
        drawText("5小时剩余", rect: NSRect(x: columns.primary.minX + 8, y: table.minY + 9, width: columns.primary.width - 16, height: 18), font: .systemFont(ofSize: 11, weight: .semibold), color: color)
        drawText("周额度剩余", rect: NSRect(x: columns.weekly.minX + 8, y: table.minY + 9, width: columns.weekly.width - 16, height: 18), font: .systemFont(ofSize: 11, weight: .semibold), color: color)
        drawText("重置时间", rect: NSRect(x: columns.reset.minX + 8, y: table.minY + 9, width: columns.reset.width - 16, height: 18), font: .systemFont(ofSize: 11, weight: .semibold), color: color)
        drawText("状态", rect: NSRect(x: columns.status.minX + 6, y: table.minY + 9, width: columns.status.width - 10, height: 18), font: .systemFont(ofSize: 11, weight: .semibold), color: color)
    }

    private func drawRow(title: String, limitID: String, accent: NSColor, fallback: String, rect: NSRect, columns: TableColumns) {
        let selected = selectedQuota == .all
            || (selectedQuota == .codex && limitID == QuotaViewOption.codex.liveLimitID)
            || (selectedQuota == .claude && limitID == QuotaViewOption.claude.liveLimitID)
        let limit = limits.first { $0.id == limitID }
        if selected {
            NSColor.white.withAlphaComponent(0.025).setFill()
            rect.fill()
        }
        drawVerticalSeparators(columns: columns, row: rect)

        let dotY = rect.minY + 25
        drawDot(color: limit == nil ? NSColor.white.withAlphaComponent(0.26) : accent, at: NSPoint(x: columns.platform.minX + 12, y: dotY))
        drawText(
            title,
            rect: NSRect(x: columns.platform.minX + 26, y: rect.minY + 15, width: columns.platform.width - 28, height: 20),
            font: .systemFont(ofSize: 12, weight: .bold),
            color: NSColor.white.withAlphaComponent(selected ? 0.92 : 0.72)
        )

        drawWindowCell(window: limit?.primary, fallback: fallback, accent: accent, rect: rowCell(columns.primary, row: rect))
        drawWindowCell(window: limit?.secondary, fallback: fallback, accent: accent, rect: rowCell(columns.weekly, row: rect))
        drawResetCell(primary: limit?.primary, secondary: limit?.secondary, fallback: fallback, rect: rowCell(columns.reset, row: rect))
        drawStatusCell(limit: limit, accent: accent, fallback: fallback, rect: rowCell(columns.status, row: rect))
    }

    private func rowCell(_ column: NSRect, row: NSRect) -> NSRect {
        NSRect(x: column.minX + 8, y: row.minY + 7, width: column.width - 16, height: row.height - 14)
    }

    private func drawWindowCell(window: RateWindow?, fallback: String, accent: NSColor, rect: NSRect) {
        let percent = window?.remainingPercent ?? -1
        let value = percent < 0 ? "--" : "\(Int(round(percent)))%"
        drawText(value, rect: NSRect(x: rect.minX, y: rect.minY, width: rect.width, height: 24), font: .monospacedDigitSystemFont(ofSize: 17, weight: .bold), color: percent < 0 ? NSColor.white.withAlphaComponent(0.42) : colorForRemaining(percent: percent, accent: accent))

        let track = NSRect(x: rect.minX, y: rect.minY + 27, width: rect.width, height: 5)
        NSColor.white.withAlphaComponent(0.10).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2.5, yRadius: 2.5).fill()
        if percent >= 0 {
            let fill = NSRect(x: track.minX, y: track.minY, width: max(6, track.width * CGFloat(min(100, percent) / 100)), height: track.height)
            colorForRemaining(percent: percent, accent: accent).withAlphaComponent(0.92).setFill()
            NSBezierPath(roundedRect: fill, xRadius: 2.5, yRadius: 2.5).fill()
        }

        let note = window == nil ? fallback : "官方额度 100%"
        drawText(note, rect: NSRect(x: rect.minX, y: rect.minY + 34, width: rect.width, height: 16), font: .systemFont(ofSize: 9.5, weight: .medium), color: NSColor.white.withAlphaComponent(0.42))
    }

    private func drawResetCell(primary: RateWindow?, secondary: RateWindow?, fallback: String, rect: NSRect) {
        let window = primary?.resetsAt != nil ? primary : secondary
        guard let resetDate = window?.resetsAt else {
            drawText(fallback, rect: NSRect(x: rect.minX, y: rect.minY + 16, width: rect.width, height: 18), font: .systemFont(ofSize: 10.5, weight: .semibold), color: NSColor.white.withAlphaComponent(0.42))
            return
        }
        drawText("\(compactResetRelative(resetDate)) 后", rect: NSRect(x: rect.minX, y: rect.minY + 1, width: rect.width, height: 22), font: .monospacedDigitSystemFont(ofSize: 15, weight: .bold), color: NSColor.white.withAlphaComponent(0.86))
        drawText(resetClockText(resetDate), rect: NSRect(x: rect.minX, y: rect.minY + 25, width: rect.width, height: 18), font: .systemFont(ofSize: 9.5, weight: .medium), color: NSColor.white.withAlphaComponent(0.44))
    }

    private func drawStatusCell(limit: LiveRateLimit?, accent: NSColor, fallback: String, rect: NSRect) {
        let hasLimit = limit != nil
        drawDot(color: hasLimit ? accent : NSColor.white.withAlphaComponent(0.26), at: NSPoint(x: rect.minX, y: rect.minY + 20))
        drawText(hasLimit ? "正常" : fallback, rect: NSRect(x: rect.minX + 12, y: rect.minY + 11, width: rect.width - 12, height: 20), font: .systemFont(ofSize: 10.5, weight: .semibold), color: NSColor.white.withAlphaComponent(hasLimit ? 0.78 : 0.42))
    }

    private func colorForRemaining(percent: Double, accent: NSColor) -> NSColor {
        if percent <= 15 { return .systemRed }
        if percent <= 35 { return .systemOrange }
        return accent
    }

    private func drawSeparator(y: CGFloat, table: NSRect, alpha: CGFloat) {
        NSColor.white.withAlphaComponent(alpha).setStroke()
        let path = NSBezierPath()
        path.lineWidth = 1
        path.move(to: NSPoint(x: table.minX, y: y))
        path.line(to: NSPoint(x: table.maxX, y: y))
        path.stroke()
    }

    private func drawVerticalSeparators(columns: TableColumns, row: NSRect) {
        let xs = [columns.primary.minX, columns.weekly.minX, columns.reset.minX, columns.status.minX]
        NSColor.white.withAlphaComponent(0.06).setStroke()
        for x in xs {
            let path = NSBezierPath()
            path.lineWidth = 1
            path.move(to: NSPoint(x: x, y: row.minY + 14))
            path.line(to: NSPoint(x: x, y: row.maxY - 14))
            path.stroke()
        }
    }

    private func resetClockText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_Hans_CN")
        formatter.timeZone = appTimeZone()
        formatter.dateFormat = Calendar.current.isDateInToday(date) ? "预计 HH:mm" : "预计 E HH:mm"
        return formatter.string(from: date)
    }

    private func drawDot(color: NSColor, at point: NSPoint) {
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: point.x, y: point.y, width: 7, height: 7)).fill()
    }

    private func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(in: rect, withAttributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ])
    }
}

final class PlatformQuotaRingsOverviewView: NSView {
    var limits: [LiveRateLimit] = [] { didSet { needsDisplay = true } }
    var report = TokenReport(scannedAt: Date()) { didSet { needsDisplay = true } }
    var codexReport: TokenReport? { didSet { needsDisplay = true } }
    var geminiReport: TokenReport? { didSet { needsDisplay = true } }
    var claudeReport: TokenReport? { didSet { needsDisplay = true } }
    var apiReport: TokenReport? { didSet { needsDisplay = true } }
    var serviceStatus: CodexServiceStatusSnapshot? { didSet { needsDisplay = true } }
    var claudeServiceStatus: CodexServiceStatusSnapshot? { didSet { needsDisplay = true } }
    var costText = "" { didSet { needsDisplay = true } }
    private var statusHitRects: [QuotaViewOption: NSRect] = [:]
    private var hoverRegions: [(rect: NSRect, tooltip: String)] = []

    var preferredHeight: CGFloat {
        208 + CGFloat(QuotaViewOption.visiblePlatformCases.count) * 46
    }

    override var isFlipped: Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        ))
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // More specific hover regions are registered after their broader row.
        toolTip = hoverRegions.last { $0.rect.contains(point) }?.tooltip
    }

    override func mouseExited(with event: NSEvent) {
        toolTip = nil
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        hoverRegions.removeAll()
        let codex = codexLimit(from: limits)
        let gemini = limits.first { $0.id == QuotaViewOption.gemini.liveLimitID }
        let claude = limits.first { $0.id == QuotaViewOption.claude.liveLimitID }
        let fable = limits.first { $0.id == claudeFableLiveLimitID }
        let enabled = QuotaViewOption.visiblePlatformCases
        let ringSources = enabled.filter { $0 == .codex || $0 == .gemini || $0 == .claude }
        let showsFable = enabled.contains(.claude) && AppSettings.showCombinedFableEnabled && fable != nil && ringSources.count <= 2
        let ringRadius: CGFloat = ringSources.count >= 3 ? 39 : 46
        let ringLineWidth: CGFloat = ringSources.count >= 3 ? 8.5 : 10

        for (index, source) in ringSources.enumerated() {
            let centerRatio: CGFloat
            if ringSources.count == 1 {
                centerRatio = showsFable ? 0.38 : 0.5
            } else if ringSources.count == 2 {
                if index == 0 {
                    centerRatio = showsFable ? 0.25 : 0.27
                } else {
                    centerRatio = showsFable ? 0.62 : 0.73
                }
            } else {
                centerRatio = [0.19, 0.50, 0.81][index]
            }
            let center = NSPoint(x: bounds.minX + bounds.width * centerRatio, y: bounds.minY + 66)
            switch source {
            case .codex:
                drawRingBlock(
                    title: "Codex",
                    target: .codex,
                    limit: codex,
                    metric: AppSettings.codexHomeRingMetric,
                    center: center,
                    radius: ringRadius,
                    lineWidth: ringLineWidth
                )
            case .gemini:
                if let gemini {
                    let metric: HomeQuotaRingMetric = gemini.secondary != nil ? .weekly : .fiveHour
                    drawRingBlock(
                        title: "Gemini",
                        target: .gemini,
                        limit: gemini,
                        metric: metric,
                        center: center,
                        radius: ringRadius,
                        lineWidth: ringLineWidth
                    )
                } else {
                    drawGeminiLocalRingBlock(
                        center: center,
                        radius: ringRadius,
                        lineWidth: ringLineWidth,
                        report: geminiReport
                    )
                }
            case .claude:
                drawRingBlock(
                    title: "Claude",
                    target: .claude,
                    limit: claude,
                    metric: AppSettings.claudeHomeRingMetric,
                    center: center,
                    radius: ringRadius,
                    lineWidth: ringLineWidth,
                    fableWindow: fable?.secondary
                )
            case .api, .all:
                break
            }
        }
        if showsFable, let fable {
            drawFableSatellite(
                limit: fable,
                center: NSPoint(x: bounds.minX + bounds.width * (ringSources.count == 1 ? 0.74 : 0.89), y: bounds.minY + 88)
            )
        }

        let table = NSRect(x: bounds.minX, y: bounds.minY + 172, width: bounds.width, height: max(44, bounds.height - 172))
        drawQuotaTable(table: table, codex: codex, gemini: gemini, claude: claude)

    }

    func statusTarget(at point: NSPoint) -> QuotaViewOption? {
        for (target, rect) in statusHitRects where rect.insetBy(dx: -4, dy: -4).contains(point) {
            return target
        }
        return nil
    }

    private func codexLimit(from limits: [LiveRateLimit]) -> LiveRateLimit? {
        limits.first { $0.id == QuotaViewOption.codex.liveLimitID }
    }

    private func drawRingBlock(title: String, target: QuotaViewOption, limit: LiveRateLimit?, metric: HomeQuotaRingMetric, center: NSPoint, radius: CGFloat = 46, lineWidth: CGFloat = 10, fableWindow: RateWindow? = nil) {
        let window = selectedWindow(from: limit, metric: metric)
        let percent = displayedRemainingPercent(window, target: target)
        let accent = displayedRemainingColor(window, target: target, percent: percent)
        let labelColor = platformBrandColor(target)
        drawRing(center: center, radius: radius, lineWidth: lineWidth, percent: percent, color: accent)
        if let comparison = remainingComparison(for: window) {
            drawExpectedRemainingMarker(
                percent: comparison.expectedRemainingPercent,
                actual: comparison.actualRemainingPercent,
                center: center,
                radius: radius,
                lineWidth: lineWidth
            )
        }
        let value = percent < 0 ? "--" : "\(Int(round(percent)))%"
        let valueFontSize: CGFloat = radius < 42 ? 20 : 24
        drawText(value, rect: NSRect(x: center.x - 50, y: center.y - 14, width: 100, height: 30), font: .monospacedDigitSystemFont(ofSize: valueFontSize, weight: .bold), color: .white, alignment: .center)
        drawText(title, rect: NSRect(x: center.x - 66, y: center.y + 51, width: 132, height: 19), font: .systemFont(ofSize: 14, weight: .bold), color: labelColor, alignment: .center)
        drawText(metric.title, rect: NSRect(x: center.x - 66, y: center.y + 70, width: 132, height: 16), font: .systemFont(ofSize: 10.5, weight: .semibold), color: NSColor.white.withAlphaComponent(0.62), alignment: .center)
        drawText(resetSubtitle(window), rect: NSRect(x: center.x - 66, y: center.y + 86, width: 132, height: 15), font: .systemFont(ofSize: 10, weight: .semibold), color: NSColor.white.withAlphaComponent(0.42), alignment: .center)
        hoverRegions.append((
            rect: NSRect(x: center.x - 62, y: center.y - 58, width: 124, height: 160),
            tooltip: ringTooltip(title: title, target: target, window: window, metric: metric, capturedAt: limit?.capturedAt, fableWindow: fableWindow)
        ))
    }

    private func drawGeminiLocalRingBlock(center: NSPoint, radius: CGFloat, lineWidth: CGFloat, report: TokenReport?) {
        let usage = report?.usage ?? Usage()
        let hasInput = usage.input > 0
        let percent = hasInput ? usage.cachePercent : -1
        let brand = platformBrandColor(.gemini)
        let accent = hasInput ? brand : NSColor.white.withAlphaComponent(0.28)
        drawRing(center: center, radius: radius, lineWidth: lineWidth, percent: percent, color: accent)

        let value = hasInput ? "\(Int(round(percent)))%" : "--"
        let valueFontSize: CGFloat = radius < 42 ? 20 : 24
        drawText(value, rect: NSRect(x: center.x - 50, y: center.y - 14, width: 100, height: 30), font: .monospacedDigitSystemFont(ofSize: valueFontSize, weight: .bold), color: .white, alignment: .center)
        drawText("Gemini", rect: NSRect(x: center.x - 66, y: center.y + 51, width: 132, height: 19), font: .systemFont(ofSize: 14, weight: .bold), color: brand, alignment: .center)
        drawText(t(.cacheHit), rect: NSRect(x: center.x - 66, y: center.y + 70, width: 132, height: 16), font: .systemFont(ofSize: 10.5, weight: .semibold), color: NSColor.white.withAlphaComponent(0.62), alignment: .center)
        let tokenSubtitle: String
        if usage.total > 0 {
            let prefix = AppLanguage.current == .english ? "Local" : "本地"
            tokenSubtitle = "\(prefix) · \(compactDashboardMetric(usage.total))"
        } else {
            tokenSubtitle = t(.geminiNoLocalUsage)
        }
        drawText(tokenSubtitle, rect: NSRect(x: center.x - 66, y: center.y + 86, width: 132, height: 15), font: .systemFont(ofSize: 10, weight: .semibold), color: NSColor.white.withAlphaComponent(0.42), alignment: .center)
        hoverRegions.append((
            rect: NSRect(x: center.x - 62, y: center.y - 58, width: 124, height: 160),
            tooltip: geminiRingTooltip(report: report)
        ))
    }

    private func geminiRingTooltip(report: TokenReport?) -> String {
        var lines = [
            "Gemini · \(t(.cacheHit))",
            t(.geminiNoQuotaAPINote)
        ]
        if let report, report.usage.total > 0 {
            lines.append("\(t(.cacheHit)) \(String(format: "%.1f%%", report.usage.cachePercent))")
            lines.append("\(t(.input)) \(formatFull(report.usage.input))")
            lines.append("\(t(.cached)) \(formatFull(report.usage.cachedInput))")
            lines.append("\(t(.fresh)) \(formatFull(report.usage.freshInput))")
            lines.append("\(t(.output)) \(formatFull(report.usage.output))")
            lines.append("\(t(.sessions)) \(report.sessions) · \(t(.turns)) \(report.turns)")
            let estimate = APICostEstimator.estimate(report: report)
            if estimate.hasPricedUsage {
                lines.append("\(t(.apiEquivalent)) \(displayAPIMoney(estimate.usdValue))")
            }
        } else {
            lines.append(t(.geminiNoLocalUsage))
        }
        return lines.joined(separator: "\n")
    }

    private func drawFableSatellite(limit: LiveRateLimit, center: NSPoint) {
        let window = limit.secondary
        let percent = window?.remainingPercent ?? -1
        let radius: CGFloat = 26
        let lineWidth: CGFloat = 7
        let accent = displayedRemainingColor(window, target: .claude, percent: percent)
        drawRing(center: center, radius: radius, lineWidth: lineWidth, percent: percent, color: accent)
        if let comparison = remainingComparison(for: window) {
            drawExpectedRemainingMarker(
                percent: comparison.expectedRemainingPercent,
                actual: comparison.actualRemainingPercent,
                center: center,
                radius: radius,
                lineWidth: lineWidth
            )
        }
        let value = percent < 0 ? "--" : "\(Int(round(percent)))%"
        let innerClearWidth = (radius - lineWidth / 2) * 2 - 2
        drawText(
            value,
            rect: NSRect(x: center.x - 32, y: center.y - 10, width: 64, height: 20),
            font: fittedMonospacedFont(for: value, baseSize: 15, weight: .bold, maxWidth: innerClearWidth),
            color: .white,
            alignment: .center
        )
        drawText("Fable", rect: NSRect(x: center.x - 42, y: center.y + 33, width: 84, height: 15), font: .systemFont(ofSize: 10.5, weight: .bold), color: .systemOrange, alignment: .center)
        drawText(resetSubtitle(window), rect: NSRect(x: center.x - 42, y: center.y + 48, width: 84, height: 14), font: .systemFont(ofSize: 9, weight: .semibold), color: NSColor.white.withAlphaComponent(0.42), alignment: .center)
        hoverRegions.append((
            rect: NSRect(x: center.x - 44, y: center.y - 34, width: 88, height: 98),
            tooltip: ringTooltip(title: "Fable", target: .claude, window: window, metric: .weekly, capturedAt: limit.capturedAt)
        ))
    }

    private func fittedMonospacedFont(for text: String, baseSize: CGFloat, weight: NSFont.Weight, maxWidth: CGFloat) -> NSFont {
        var size = baseSize
        var font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
        while (text as NSString).size(withAttributes: [.font: font]).width > maxWidth, size > 8 {
            size -= 0.5
            font = .monospacedDigitSystemFont(ofSize: size, weight: weight)
        }
        return font
    }

    private func drawRing(center: NSPoint, radius: CGFloat, lineWidth: CGFloat, percent: Double, color: NSColor) {
        let rect = NSRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        NSColor.white.withAlphaComponent(0.16).setStroke()
        let base = NSBezierPath()
        base.appendArc(withCenter: center, radius: radius, startAngle: 125, endAngle: 415)
        base.lineWidth = lineWidth
        base.lineCapStyle = .round
        base.stroke()
        guard percent >= 0 else { return }
        color.setStroke()
        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: radius, startAngle: 125, endAngle: 125 + 290 * CGFloat(min(100, percent) / 100))
        arc.lineWidth = lineWidth
        arc.lineCapStyle = .round
        arc.stroke()
        _ = rect
    }

    private func drawExpectedRemainingMarker(percent: Double, actual: Double, center: NSPoint, radius: CGFloat, lineWidth: CGFloat) {
        let clamped = max(0, min(100, percent)) / 100
        let angle = (125 + 290 * CGFloat(clamped)) * .pi / 180
        let radial = NSPoint(x: cos(angle), y: sin(angle))
        let markerCenter = NSPoint(
            x: center.x + radial.x * radius,
            y: center.y + radial.y * radius
        )
        let markerLength = max(15, lineWidth * 1.9)
        let halfLength = markerLength / 2
        let marker = NSBezierPath()
        marker.lineWidth = max(2.4, lineWidth * 0.32)
        marker.lineCapStyle = .round
        marker.move(to: NSPoint(
            x: markerCenter.x - radial.x * halfLength,
            y: markerCenter.y - radial.y * halfLength
        ))
        marker.line(to: NSPoint(
            x: markerCenter.x + radial.x * halfLength,
            y: markerCenter.y + radial.y * halfLength
        ))
        expectedRemainingMarkerColor(expected: percent, actual: actual).setStroke()
        marker.stroke()
    }

    private func drawQuotaTable(table: NSRect, codex: LiveRateLimit?, gemini: LiveRateLimit?, claude: LiveRateLimit?) {
        statusHitRects.removeAll()
        NSColor.white.withAlphaComponent(0.055).setFill()
        NSBezierPath(roundedRect: table, xRadius: 8, yRadius: 8).fill()
        NSColor.white.withAlphaComponent(0.13).setStroke()
        let border = NSBezierPath(roundedRect: table.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 1
        border.stroke()

        let columns: [(String, CGFloat, CGFloat)] = [
            (platformHeader, 12, 84), ("5h", 102, 58), (inputOutputHeader, 178, 104), (statusHeader, 292, 80)
        ]
        for (title, x, width) in columns {
            drawText(title, rect: NSRect(x: table.minX + x, y: table.minY + 9, width: width, height: 15), font: .systemFont(ofSize: 9.5, weight: .semibold), color: NSColor.white.withAlphaComponent(0.55), alignment: .left)
        }
        drawSeparator(y: table.minY + 32, in: table, alpha: 0.10)
        let sources = QuotaViewOption.visiblePlatformCases
        for (index, source) in sources.enumerated() {
            let y = table.minY + 40 + CGFloat(index) * 46
            if index > 0 {
                drawSeparator(y: y - 8, in: table, alpha: 0.07)
            }
            switch source {
            case .codex:
                drawTableRow(table: table, y: y, title: "Codex", target: .codex, limit: codex, report: codexReport)
            case .gemini:
                drawTableRow(table: table, y: y, title: "Gemini", target: .gemini, limit: gemini, report: geminiReport)
            case .claude:
                drawTableRow(table: table, y: y, title: "Claude", target: .claude, limit: claude, report: claudeReport)
            case .api:
                drawTableRow(table: table, y: y, title: "API", target: .api, limit: nil, report: apiReport)
            case .all:
                break
            }
        }
    }

    private func drawTableRow(table: NSRect, y: CGFloat, title: String, target: QuotaViewOption, limit: LiveRateLimit?, report: TokenReport?) {
        let primaryPercent = displayedRemainingPercent(limit?.primary, target: target)
        let primaryColor = displayedRemainingColor(limit?.primary, target: target, percent: primaryPercent)
        let rowStatus = platformStatus(target: target)
        hoverRegions.append((
            rect: NSRect(x: table.minX, y: y - 4, width: table.width, height: 42),
            tooltip: rowTooltip(title: title, target: target, limit: limit, report: report)
        ))
        drawText(title, rect: NSRect(x: table.minX + 14, y: y + 7, width: 74, height: 18), font: .systemFont(ofSize: 12, weight: .semibold), color: platformBrandColor(target), alignment: .left)
        drawText(percentText(primaryPercent), rect: NSRect(x: table.minX + 102, y: y + 7, width: 58, height: 18), font: .monospacedDigitSystemFont(ofSize: 13, weight: .bold), color: primaryColor, alignment: .left)
        drawText(inputOutputText(report), rect: NSRect(x: table.minX + 178, y: y + 7, width: 104, height: 18), font: .monospacedDigitSystemFont(ofSize: 11.5, weight: .bold), color: NSColor.white.withAlphaComponent(0.90), alignment: .left)
        let statusRect = NSRect(x: table.minX + 292, y: y + 1, width: 80, height: 32)
        statusHitRects[target] = statusRect
        hoverRegions.append((rect: statusRect, tooltip: serviceStatusTooltip(title: title, target: target)))
        rowStatus.color.setFill()
        NSBezierPath(ovalIn: NSRect(x: statusRect.minX, y: y + 12, width: 8, height: 8)).fill()
        drawText(rowStatus.text, rect: NSRect(x: statusRect.minX + 14, y: y + 7, width: statusRect.width - 14, height: 18), font: .systemFont(ofSize: 11, weight: .semibold), color: .white, alignment: .left)
    }

    private func platformStatus(target: QuotaViewOption) -> (text: String, color: NSColor) {
        if target == .gemini {
            let hasData = (geminiReport?.usage.total ?? 0) > 0
            return (hasData ? t(.geminiLocalTracked) : t(.geminiNoLocalUsage), hasData ? platformBrandColor(.gemini) : NSColor.white.withAlphaComponent(0.28))
        }
        if target == .api {
            let hasData = (apiReport?.usage.total ?? 0) > 0
            return (hasData ? t(.geminiLocalTracked) : t(.geminiNoLocalUsage), hasData ? NSColor.systemTeal : NSColor.white.withAlphaComponent(0.28))
        }
        let snapshot = target == .codex ? serviceStatus : claudeServiceStatus
        guard let snapshot else {
            return (t(.codexStatusUnavailable), NSColor.white.withAlphaComponent(0.28))
        }
        return (localizedCodexStatus(snapshot.overallStatus), codexStatusColor(snapshot.overallStatus))
    }

    private func serviceStatusTooltip(title: String, target: QuotaViewOption) -> String {
        if target == .gemini {
            return "\(title)\n\(t(.geminiDescription))\n\(t(.geminiNoQuotaAPINote))"
        }
        if target == .api {
            return "\(title)\nNon-subscription API usage attributed by provider or provider-qualified model ID, plus the optional local import file."
        }
        let snapshot = target == .codex ? serviceStatus : claudeServiceStatus
        guard let snapshot else {
            return "\(title)\n\(t(.codexStatusUnavailable))"
        }

        let statusLabel = AppLanguage.current == .english ? "Status" : "状态"
        let affectedLabel = AppLanguage.current == .english ? "Affected services" : "异常服务"
        let incidentLabel = AppLanguage.current == .english ? "Incident" : "故障"
        let separator = AppLanguage.current == .english ? ": " : "："
        let allOperational = AppLanguage.current == .english
            ? "All monitored services are operational"
            : "监测到的服务均正常"
        var lines = [title, "\(statusLabel)\(separator)\(localizedCodexStatus(snapshot.overallStatus))"]

        let affected = snapshot.degradedComponents
        if affected.isEmpty {
            lines.append(allOperational)
        } else {
            lines.append("\(affectedLabel)\(separator.trimmingCharacters(in: .whitespaces))")
            lines.append(contentsOf: affected.map {
                "• \($0.name)\(separator)\(localizedCodexStatus($0.status))"
            })
        }

        if let incident = snapshot.activeIncident {
            let incidentStatus = localizedCodexStatus(incident.status)
            if AppLanguage.current == .english {
                lines.append("\(incidentLabel)\(separator)\(incident.name) (\(incidentStatus))")
            } else {
                lines.append("\(incidentLabel)\(separator)\(incident.name)（\(incidentStatus)）")
            }
        }
        return lines.joined(separator: "\n")
    }

    private var platformHeader: String {
        AppLanguage.current == .english ? "Platform" : "平台"
    }

    private var inputOutputHeader: String {
        AppLanguage.current == .english ? "In / Out" : "输入/输出"
    }

    private var statusHeader: String {
        AppLanguage.current == .english ? "Status" : "状态"
    }

    private func selectedWindow(from limit: LiveRateLimit?, metric: HomeQuotaRingMetric) -> RateWindow? {
        switch metric {
        case .fiveHour: return limit?.primary
        case .weekly: return limit?.secondary
        }
    }

    private func colorForRemaining(percent: Double) -> NSColor {
        if percent < 0 { return NSColor.white.withAlphaComponent(0.28) }
        if percent <= 15 { return .systemRed }
        if percent <= 35 { return .systemOrange }
        return .systemGreen
    }

    private func expectedRemainingMarkerColor(expected: Double, actual: Double) -> NSColor {
        if actual >= expected {
            return NSColor(calibratedRed: 0.56, green: 1.0, blue: 0.16, alpha: 0.98)
        }
        return NSColor.systemYellow.withAlphaComponent(0.98)
    }

    private func remainingComparison(for window: RateWindow?) -> RingRemainingComparison? {
        guard let window,
              let comparison = paceComparison(for: window) else {
            return nil
        }
        return RingRemainingComparison(
            expectedRemainingPercent: max(0, min(100, 100 - comparison.progressPercent)),
            actualRemainingPercent: window.remainingPercent,
            status: comparison.status
        )
    }

    private func platformBrandColor(_ target: QuotaViewOption) -> NSColor {
        switch target {
        case .codex:
            return NSColor(calibratedRed: 0.45, green: 0.50, blue: 1.00, alpha: 1.0)
        case .gemini:
            return NSColor(calibratedRed: 0.18, green: 0.83, blue: 0.75, alpha: 1.0)
        case .claude:
            return NSColor(calibratedRed: 0.898, green: 0.420, blue: 0.278, alpha: 1.0)
        case .all:
            return .white
        case .api:
            return NSColor(calibratedRed: 0.42, green: 0.78, blue: 0.96, alpha: 1.0)
        }
    }

    private func resetSubtitle(_ window: RateWindow?) -> String {
        guard let window else { return "\(t(.reset)) --" }
        return "\(t(.reset)) \(compactResetRelative(window.resetsAt))"
    }

    private func ringTooltip(title: String, target: QuotaViewOption, window: RateWindow?, metric: HomeQuotaRingMetric, capturedAt: Date?, fableWindow: RateWindow? = nil) -> String {
        guard let window else {
            return "\(title) \(metric.title)\n\(t(.liveLimitUnavailable))"
        }
        var lines = [
            "\(title) \(metric.title)",
            "圈内数字：实际剩余 \(Int(round(window.remainingPercent)))%"
        ]
        if let comparison = remainingComparison(for: window) {
            lines.append("彩色标记：预计剩余 \(Int(round(comparison.expectedRemainingPercent)))%")
            switch comparison.status {
            case .ahead:
                lines.append("实际剩余低于预计，用得偏快")
            case .behind:
                lines.append("实际剩余高于预计，用得较少")
            }
        }
        if let resetsAt = window.resetsAt {
            lines.append("重置：\(relative(resetsAt))")
        } else {
            lines.append("重置：--")
        }
        if let fableWindow {
            lines.append("Fable 剩余 \(Int(round(fableWindow.remainingPercent)))% · \(t(.reset)) \(compactResetRelative(fableWindow.resetsAt))")
        }
        lines.append("数据更新：\(dataUpdatedText(capturedAt))")
        return lines.joined(separator: "\n")
    }

    private func dataUpdatedText(_ capturedAt: Date?) -> String {
        guard let capturedAt else { return "--" }
        let seconds = -capturedAt.timeIntervalSinceNow
        if seconds < 60 { return "刚刚" }
        return "\(relative(capturedAt).replacingOccurrences(of: " ago", with: ""))前"
    }

    private func rowTooltip(title: String, target: QuotaViewOption, limit: LiveRateLimit?, report: TokenReport?) -> String {
        var lines = [title]
        if target == .gemini, limit == nil {
            lines.append(t(.geminiNoQuotaAPINote))
        } else if let limit {
            if let primary = limit.primary {
                lines.append("5h \(t(.remaining)) \(Int(round(primary.remainingPercent)))% · \(t(.reset)) \(compactResetRelative(primary.resetsAt))")
            } else {
                lines.append("5h \(t(.liveLimitUnavailable))")
            }
            if let secondary = limit.secondary {
                lines.append("\(t(.weeklyLeft)) \(Int(round(secondary.remainingPercent)))% · \(t(.reset)) \(compactResetRelative(secondary.resetsAt))")
            } else {
                lines.append("\(t(.weeklyLeft)) \(t(.liveLimitUnavailable))")
            }
        } else {
            lines.append(t(.liveLimitUnavailable))
        }
        guard let report else {
            lines.append("\(t(.input)) --")
            lines.append("\(t(.output)) --")
            return lines.joined(separator: "\n")
        }
        let estimate = APICostEstimator.estimate(report: report)
        lines.append("\(t(.input)) \(formatFull(report.usage.input))")
        lines.append("\(t(.output)) \(formatFull(report.usage.output))")
        lines.append("\(t(.cached)) \(formatFull(report.usage.cachedInput))")
        lines.append("\(t(.fresh)) \(formatFull(report.usage.freshInput))")
        if estimate.hasPricedUsage {
            lines.append("\(t(.apiEquivalent)) \(displayAPIMoney(estimate.usdValue))")
        }
        return lines.joined(separator: "\n")
    }

    private func resetSummary(_ limit: LiveRateLimit?) -> String {
        guard let limit else { return t(.liveLimitUnavailable) }
        let fiveHour = limit.primary.map { compactResetRelative($0.resetsAt) } ?? "--"
        let weekly = limit.secondary.map { compactResetRelative($0.resetsAt) } ?? "--"
        return "5h \(fiveHour)  /  周 \(weekly)"
    }

    private func percentText(_ value: Double?) -> String {
        guard let value else { return "--" }
        return "\(Int(round(value)))%"
    }

    private func percentText(_ value: Double) -> String {
        value < 0 ? "--" : "\(Int(round(value)))%"
    }

    private func displayedRemainingPercent(_ window: RateWindow?, target: QuotaViewOption) -> Double {
        guard let window else {
            return -1
        }
        return window.remainingPercent
    }

    private func displayedRemainingColor(_ window: RateWindow?, target: QuotaViewOption, percent: Double) -> NSColor {
        return colorForRemaining(percent: percent)
    }

    private func inputOutputText(_ report: TokenReport?) -> String {
        guard let report else { return "-- / --" }
        return "\(compactDashboardMetric(report.usage.input)) / \(compactDashboardMetric(report.usage.output))"
    }

    private func formatFull(_ value: Int64) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    private func compactResetRelative(_ date: Date?) -> String {
        guard let date else { return "--" }
        return relative(date).replacingOccurrences(of: " ago", with: "")
    }

    private func drawSeparator(y: CGFloat, in rect: NSRect, alpha: CGFloat) {
        NSColor.white.withAlphaComponent(alpha).setStroke()
        let path = NSBezierPath()
        path.move(to: NSPoint(x: rect.minX + 12, y: y))
        path.line(to: NSPoint(x: rect.maxX - 12, y: y))
        path.stroke()
    }

    private func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor, alignment: NSTextAlignment) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(in: rect, withAttributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ])
    }
}

final class APIUsageMetricsView: NSView {
    var usage = Usage() {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard bounds.width > 0, bounds.height > 0 else { return }

        let card = bounds.insetBy(dx: 0.5, dy: 0.5)
        NSColor(calibratedWhite: 0.105, alpha: 0.94).setFill()
        NSBezierPath(roundedRect: card, xRadius: 12, yRadius: 12).fill()
        NSColor.white.withAlphaComponent(0.08).setStroke()
        let border = NSBezierPath(roundedRect: card, xRadius: 12, yRadius: 12)
        border.lineWidth = 1
        border.stroke()

        let columnWidth = bounds.width / 3
        for index in 1..<3 {
            let x = columnWidth * CGFloat(index)
            NSColor.white.withAlphaComponent(0.07).setStroke()
            let separator = NSBezierPath()
            separator.move(to: NSPoint(x: x, y: 14))
            separator.line(to: NSPoint(x: x, y: bounds.height - 14))
            separator.lineWidth = 1
            separator.stroke()
        }

        let outputShare = usage.total > 0
            ? Double(usage.output) / Double(usage.total) * 100
            : 0
        let columns: [(String, String, String, NSColor)] = [
            (t(.input), compactDashboardMetric(usage.input), "\(t(.cached)) \(compactDashboardMetric(usage.cachedInput))", .systemGreen),
            (t(.output), compactDashboardMetric(usage.output), outputShareText(outputShare), .systemCyan),
            (t(.cacheHit), String(format: "%.1f%%", usage.cachePercent), "\(t(.fresh)) \(compactDashboardMetric(usage.freshInput))", .systemTeal)
        ]

        for (index, column) in columns.enumerated() {
            let x = columnWidth * CGFloat(index) + 14
            let width = columnWidth - 28
            drawText(column.0.uppercased(), rect: NSRect(x: x, y: 13, width: width, height: 14), font: .systemFont(ofSize: 9, weight: .bold), color: NSColor.white.withAlphaComponent(0.42))
            drawText(column.1, rect: NSRect(x: x, y: 32, width: width, height: 28), font: .monospacedDigitSystemFont(ofSize: 20, weight: .bold), color: column.3)
            drawText(column.2, rect: NSRect(x: x, y: 64, width: width, height: 15), font: .systemFont(ofSize: 9, weight: .semibold), color: NSColor.white.withAlphaComponent(0.48))
        }

        let cacheColumnX = columnWidth * 2 + 14
        let track = NSRect(x: cacheColumnX, y: bounds.height - 15, width: columnWidth - 28, height: 4)
        NSColor.white.withAlphaComponent(0.10).setFill()
        NSBezierPath(roundedRect: track, xRadius: 2, yRadius: 2).fill()
        let fillWidth = track.width * CGFloat(max(0, min(100, usage.cachePercent)) / 100)
        if fillWidth > 0 {
            NSColor.systemTeal.setFill()
            NSBezierPath(roundedRect: NSRect(x: track.minX, y: track.minY, width: fillWidth, height: track.height), xRadius: 2, yRadius: 2).fill()
        }
    }

    override func accessibilityLabel() -> String? {
        "\(t(.input)) \(compactDashboardMetric(usage.input)), \(t(.output)) \(compactDashboardMetric(usage.output)), \(t(.cacheHit)) \(String(format: "%.1f%%", usage.cachePercent)), \(t(.fresh)) \(compactDashboardMetric(usage.freshInput))"
    }

    private func drawText(_ text: String, rect: NSRect, font: NSFont, color: NSColor) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineBreakMode = .byTruncatingTail
        (text as NSString).draw(in: rect, withAttributes: [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: paragraph
        ])
    }

    private func outputShareText(_ percent: Double) -> String {
        switch AppLanguage.current {
        case .chinese, .traditionalChinese:
            return String(format: "占总量 %.1f%%", percent)
        case .japanese:
            return String(format: "合計の %.1f%%", percent)
        default:
            return String(format: "%.1f%% of total", percent)
        }
    }
}

final class DashboardView: NSView {
    static let allOverviewSize = NSSize(width: 430, height: 744)
    static let singlePlatformSize = NSSize(width: 430, height: 610)
    static let idealSize = singlePlatformSize

    private var state = DashboardState()
    private let logoImageView = NSImageView()
    private let titleLabel = NSTextField(labelWithString: "AI Token Meter")
    private let totalLabel = NSTextField(labelWithString: "")
    private let detailLabel = NSTextField(labelWithString: "")
    private let usageLabel = NSTextField(labelWithString: "")
    private let refreshLabel = NSTextField(labelWithString: "")
    private let costLabel = NSTextField(labelWithString: "")
    private let quotaSegment = NSSegmentedControl(labels: QuotaViewOption.visibleSelectorOptions.map { $0.shortTitle }, trackingMode: .selectOne, target: nil, action: nil)
    private let segment = NSSegmentedControl(labels: WindowOption.allCases.map { $0.shortTitle }, trackingMode: .selectOne, target: nil, action: nil)
    private let primaryRing = RingView()
    private let weeklyRing = RingView()
    private let cacheRing = RingView()
    private let primaryBullet = QuotaBulletView()
    private let weeklyBullet = QuotaBulletView()
    private let cacheBullet = QuotaBulletView()
    private let apiUsageMetrics = APIUsageMetricsView()
    private let dayChart = UsageChartView()
    private let platformQuotaView = PlatformQuotaRingsOverviewView()
    private let serviceStatusView = CodexStatusChipView()
    private let usRelayStatusView = USRelayStatusView()
    private var usRelaySnapshot = USRelayHours.current()
    private var usRelayRowHeight: CGFloat { usRelaySnapshot == nil ? 0 : 36 }
    private let sessionsLabel = NSTextField(labelWithString: "")
    private let buttonsStack = NSStackView()
    private var buttonsByKey: [L10nKey: NSButton] = [:]
    private var quotaOptions = QuotaViewOption.visibleSelectorOptions

    var onWindowChanged: ((WindowOption) -> Void)?
    var onQuotaChanged: ((QuotaViewOption) -> Void)?
    var onRefresh: (() -> Void)?
    var onOpenDetails: (() -> Void)?
    var onOpenSettings: (() -> Void)?
    var onOpenCodexStatus: (() -> Void)?
    var onOpenPlatformStatus: ((QuotaViewOption) -> Void)?
    var onQuit: (() -> Void)?
    var onPreferredSizeChanged: ((NSSize) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { preferredPopoverSize }
    var preferredPopoverSize: NSSize {
        if state.selectedQuota == .all {
            let extraRows = max(0, QuotaViewOption.visiblePlatformCases.count - 3)
            return NSSize(
                width: Self.allOverviewSize.width,
                height: Self.allOverviewSize.height + CGFloat(extraRows) * 46 + usRelayRowHeight
            )
        }
        return NSSize(
            width: Self.singlePlatformSize.width,
            height: Self.singlePlatformSize.height + usRelayRowHeight
        )
    }

    func refreshUSRelayHours() {
        usRelaySnapshot = USRelayHours.current()
        usRelayStatusView.snapshot = usRelaySnapshot
        usRelayStatusView.isHidden = usRelaySnapshot == nil
        needsLayout = true
        onPreferredSizeChanged?(preferredPopoverSize)
    }

    func update(_ state: DashboardState) {
        self.state = state
        refreshUSRelayHours()
        let report = state.report
        let profileTotalReport = state.selectedWindow != .day && state.selectedQuota.usesCodexProfileAPI
            ? state.profileReport
            : nil
        let totalReport = profileTotalReport ?? report
        let usesProfileTotal = profileTotalReport != nil
        applyLanguage()
        titleLabel.stringValue = "AI Token Meter"
        let displayLimit = selectedLimit(from: state.liveLimits, quota: state.selectedQuota)
        let fableLimit = state.liveLimits.first { $0.id == claudeFableLiveLimitID }
        totalLabel.stringValue = headerTotalSummary(totalReport.usage.total)
        detailLabel.stringValue = usesProfileTotal
            ? "\(state.selectedWindow.title) · \(t(.profileAPISource))"
            : state.selectedWindow.title
        usageLabel.stringValue = headerUsageSummary(input: report.usage.input, output: report.usage.output)
        totalLabel.isHidden = false
        detailLabel.isHidden = false
        usageLabel.isHidden = false
        refreshLabel.stringValue = state.isLoading ? t(.refreshing) : "\(t(.updated)) \(relative(report.scannedAt))  |  \(t(.next)) \(relative(state.nextRefreshAt))"
        let apiEstimate = APICostEstimator.estimate(report: report)
        let externalAPI = ExternalAPICostStore.read()
        let showsComparisonTable = state.selectedQuota == .all
        let usesLocalMetricsCard = state.selectedQuota == .api
        let usesGeminiLocalRings = state.selectedQuota == .gemini && displayLimit == nil
        let quotaStyle = QuotaDisplayStyle.current

        configureQuotaSegment()
        quotaSegment.selectedSegment = quotaOptions.firstIndex(of: state.selectedQuota) ?? 0
        segment.selectedSegment = WindowOption.allCases.firstIndex(of: state.selectedWindow) ?? 1
        platformQuotaView.limits = state.liveLimits
        platformQuotaView.report = report
        platformQuotaView.codexReport = state.codexReport
        platformQuotaView.geminiReport = state.geminiReport
        platformQuotaView.claudeReport = state.claudeReport
        platformQuotaView.apiReport = state.apiReport
        platformQuotaView.serviceStatus = state.serviceStatus
        platformQuotaView.claudeServiceStatus = state.claudeServiceStatus
        platformQuotaView.isHidden = !showsComparisonTable
        apiUsageMetrics.usage = report.usage
        apiUsageMetrics.isHidden = !usesLocalMetricsCard

        let primary = displayLimit?.primary
        let weekly = displayLimit?.secondary
        let primaryComparison = remainingComparison(for: primary)
        let weeklyComparison = remainingComparison(for: weekly)
        let missingLiveLimitSubtitle = missingQuotaSubtitle(for: state.selectedQuota)
        let missingWeeklyLimitSubtitle = state.selectedQuota == .claude ? t(.claudeStatuslineRequired) : "\(t(.reset)) --"
        let primaryRemainingPercent = displayedRemainingPercent(primary, target: state.selectedQuota)
        let weeklyRemainingPercent = displayedRemainingPercent(weekly, target: state.selectedQuota)
        let primaryTooltipHeader = "\(state.selectedQuota.shortTitle) \(t(.fiveHourLeft))"
        let weeklyTooltipHeader = "\(state.selectedQuota.shortTitle) \(t(.weeklyLeft))"
        let quotaDataUpdatedTooltip = dataUpdatedText(displayLimit?.capturedAt)
        if usesGeminiLocalRings {
            let geminiBrand = NSColor(calibratedRed: 0.18, green: 0.83, blue: 0.75, alpha: 1.0)
            let cachePercent = report.usage.input > 0 ? report.usage.cachePercent : -1
            let cacheSub = report.usage.input > 0
                ? "\(compact(report.usage.freshInput)) \(t(.fresh).lowercased())"
                : t(.geminiNoLocalUsage)
            primaryRing.percent = cachePercent
            primaryRing.title = t(.cacheHit)
            primaryRing.subtitle = cacheSub
            primaryRing.color = cachePercent < 0 ? NSColor.white.withAlphaComponent(0.28) : geminiBrand
            primaryRing.tooltipHeader = nil
            primaryRing.dataUpdatedTooltip = nil
            primaryRing.resetTooltip = nil
            primaryRing.remainingComparison = nil

            primaryBullet.actualRemainingPercent = cachePercent
            primaryBullet.title = t(.cacheHit)
            primaryBullet.subtitle = cacheSub
            primaryBullet.color = primaryRing.color
            primaryBullet.tooltipHeader = nil
            primaryBullet.dataUpdatedTooltip = nil
            primaryBullet.resetTooltip = nil
            primaryBullet.remainingComparison = nil

            let topModel = report.modelBreakdown.first
            let topShare: Double
            let topModelSubtitle: String
            if let topModel, report.usage.total > 0 {
                topShare = min(100, max(0, Double(topModel.usage.total) / Double(report.usage.total) * 100))
                topModelSubtitle = shortenedGeminiModelLabel(topModel.name)
            } else {
                topShare = -1
                topModelSubtitle = "--"
            }
            let modelRingColor = topShare < 0
                ? NSColor.white.withAlphaComponent(0.28)
                : NSColor(calibratedRed: 0.45, green: 0.50, blue: 1.00, alpha: 1.0)
            weeklyRing.percent = topShare
            weeklyRing.title = t(.geminiTopModelShare)
            weeklyRing.subtitle = topModelSubtitle
            weeklyRing.color = modelRingColor
            weeklyRing.tooltipHeader = nil
            weeklyRing.dataUpdatedTooltip = nil
            weeklyRing.resetTooltip = nil
            weeklyRing.remainingComparison = nil

            weeklyBullet.actualRemainingPercent = topShare
            weeklyBullet.title = t(.geminiTopModelShare)
            weeklyBullet.subtitle = topModelSubtitle
            weeklyBullet.color = modelRingColor
            weeklyBullet.tooltipHeader = nil
            weeklyBullet.dataUpdatedTooltip = nil
            weeklyBullet.resetTooltip = nil
            weeklyBullet.remainingComparison = nil

            let activityPercent: Double
            let activitySubtitle: String
            if state.selectedWindow == .day {
                let activeHours = report.byHour.filter { $0.usage.total > 0 }.count
                activityPercent = Double(activeHours) / 24.0 * 100.0
                activitySubtitle = "\(activeHours)/24h"
            } else {
                let totalDays = state.selectedWindow == .week ? 7 : 30
                let activeDays = report.byDay.filter { $0.usage.total > 0 }.count
                activityPercent = min(100, Double(activeDays) / Double(totalDays) * 100.0)
                activitySubtitle = "\(activeDays)/\(totalDays)d"
            }
            cacheRing.percent = report.usage.total > 0 ? activityPercent : -1
            cacheRing.title = t(.geminiWindowActivity)
            cacheRing.subtitle = activitySubtitle
            cacheRing.color = report.usage.total > 0 ? .systemGreen : NSColor.white.withAlphaComponent(0.28)
            cacheRing.tooltipHeader = nil
            cacheRing.dataUpdatedTooltip = nil
            cacheRing.resetTooltip = nil
            cacheRing.remainingComparison = nil

            cacheBullet.actualRemainingPercent = cacheRing.percent
            cacheBullet.title = t(.geminiWindowActivity)
            cacheBullet.subtitle = activitySubtitle
            cacheBullet.color = cacheRing.color
            cacheBullet.tooltipHeader = nil
            cacheBullet.dataUpdatedTooltip = nil
            cacheBullet.resetTooltip = nil
            cacheBullet.remainingComparison = nil

            primaryRing.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .rings
            primaryBullet.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .bullet
            weeklyRing.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .rings
            weeklyBullet.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .bullet
            cacheRing.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle == .bullet
            cacheBullet.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .bullet
        } else {
        primaryRing.percent = primaryRemainingPercent
        primaryRing.title = t(.fiveHourLeft)
        primaryRing.subtitle = primary.map { "\(t(.reset)) \(compactResetRelative($0.resetsAt))" } ?? missingLiveLimitSubtitle
        primaryRing.color = displayedRemainingColor(primary, target: state.selectedQuota, percent: primaryRing.percent)
        primaryRing.tooltipHeader = primaryTooltipHeader
        primaryRing.dataUpdatedTooltip = quotaDataUpdatedTooltip
        primaryRing.resetTooltip = primary?.resetsAt.map { relative($0) }
        primaryRing.remainingComparison = primaryComparison
        primaryRing.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .rings

        primaryBullet.actualRemainingPercent = primaryRemainingPercent
        primaryBullet.title = t(.fiveHourLeft)
        primaryBullet.subtitle = primary.map { "\(t(.reset)) \(compactResetRelative($0.resetsAt))" } ?? missingLiveLimitSubtitle
        primaryBullet.color = displayedRemainingColor(primary, target: state.selectedQuota, percent: primaryBullet.actualRemainingPercent)
        primaryBullet.tooltipHeader = primaryTooltipHeader
        primaryBullet.dataUpdatedTooltip = quotaDataUpdatedTooltip
        primaryBullet.resetTooltip = primary?.resetsAt.map { relative($0) }
        primaryBullet.remainingComparison = primaryComparison
        primaryBullet.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .bullet

        weeklyRing.percent = weeklyRemainingPercent
        weeklyRing.title = t(.weeklyLeft)
        weeklyRing.subtitle = weekly.map { "\(t(.reset)) \(compactResetRelative($0.resetsAt))" } ?? missingWeeklyLimitSubtitle
        weeklyRing.color = displayedRemainingColor(weekly, target: state.selectedQuota, percent: weeklyRing.percent)
        weeklyRing.tooltipHeader = weeklyTooltipHeader
        weeklyRing.dataUpdatedTooltip = quotaDataUpdatedTooltip
        weeklyRing.resetTooltip = weekly?.resetsAt.map { relative($0) }
        weeklyRing.remainingComparison = weeklyComparison
        weeklyRing.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .rings

        weeklyBullet.actualRemainingPercent = weeklyRemainingPercent
        weeklyBullet.title = t(.weeklyLeft)
        weeklyBullet.subtitle = weekly.map { "\(t(.reset)) \(compactResetRelative($0.resetsAt))" } ?? missingWeeklyLimitSubtitle
        weeklyBullet.color = displayedRemainingColor(weekly, target: state.selectedQuota, percent: weeklyBullet.actualRemainingPercent)
        weeklyBullet.tooltipHeader = weeklyTooltipHeader
        weeklyBullet.dataUpdatedTooltip = quotaDataUpdatedTooltip
        weeklyBullet.resetTooltip = weekly?.resetsAt.map { relative($0) }
        weeklyBullet.remainingComparison = weeklyComparison
        weeklyBullet.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .bullet

        let fableWindow = fableLimit?.secondary
        let showsFableAsThirdRing = state.selectedQuota == .claude
            && AppSettings.claudeThirdRingMetric == .fable
            && fableWindow != nil
        if showsFableAsThirdRing, let fableWindow {
            let fableRemaining = fableWindow.remainingPercent
            let fableComparison = remainingComparison(for: fableWindow)
            cacheRing.percent = fableRemaining
            cacheRing.title = "Fable"
            cacheRing.subtitle = "\(t(.reset)) \(compactResetRelative(fableWindow.resetsAt))"
            cacheRing.color = displayedRemainingColor(fableWindow, target: .claude, percent: fableRemaining)
            cacheRing.tooltipHeader = "Fable \(t(.weeklyLeft))"
            cacheRing.dataUpdatedTooltip = dataUpdatedText(fableLimit?.capturedAt)
            cacheRing.resetTooltip = fableWindow.resetsAt.map { relative($0) }
            cacheRing.remainingComparison = fableComparison

            cacheBullet.actualRemainingPercent = fableRemaining
            cacheBullet.title = "Fable"
            cacheBullet.subtitle = "\(t(.reset)) \(compactResetRelative(fableWindow.resetsAt))"
            cacheBullet.color = displayedRemainingColor(fableWindow, target: .claude, percent: fableRemaining)
            cacheBullet.tooltipHeader = "Fable \(t(.weeklyLeft))"
            cacheBullet.dataUpdatedTooltip = dataUpdatedText(fableLimit?.capturedAt)
            cacheBullet.resetTooltip = fableWindow.resetsAt.map { relative($0) }
            cacheBullet.remainingComparison = fableComparison
        } else {
            cacheRing.percent = report.usage.cachePercent
            cacheRing.title = t(.cacheHit)
            cacheRing.subtitle = "\(compact(report.usage.freshInput)) \(t(.fresh).lowercased())"
            cacheRing.color = NSColor.systemTeal
            cacheRing.tooltipHeader = nil
            cacheRing.dataUpdatedTooltip = nil
            cacheRing.resetTooltip = nil
            cacheRing.remainingComparison = nil

            cacheBullet.actualRemainingPercent = report.usage.cachePercent
            cacheBullet.title = t(.cacheHit)
            cacheBullet.subtitle = "\(compact(report.usage.freshInput)) \(t(.fresh).lowercased())"
            cacheBullet.color = NSColor.systemTeal
            cacheBullet.tooltipHeader = nil
            cacheBullet.dataUpdatedTooltip = nil
            cacheBullet.resetTooltip = nil
            cacheBullet.remainingComparison = nil
        }
        cacheRing.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle == .bullet
        cacheBullet.isHidden = showsComparisonTable || usesLocalMetricsCard || quotaStyle != .bullet
        }

        dayChart.selectedWindow = state.selectedWindow
        dayChart.days = report.byDay
        dayChart.hours = report.byHour
        dayChart.codexDays = showsComparisonTable ? (state.codexReport?.byDay ?? []) : []
        dayChart.codexHours = showsComparisonTable ? (state.codexReport?.byHour ?? []) : []
        dayChart.geminiDays = showsComparisonTable ? (state.geminiReport?.byDay ?? []) : []
        dayChart.geminiHours = showsComparisonTable ? (state.geminiReport?.byHour ?? []) : []
        dayChart.claudeDays = showsComparisonTable ? (state.claudeReport?.byDay ?? []) : []
        dayChart.claudeHours = showsComparisonTable ? (state.claudeReport?.byHour ?? []) : []
        dayChart.apiDays = showsComparisonTable ? (state.apiReport?.byDay ?? []) : []
        dayChart.apiHours = showsComparisonTable ? (state.apiReport?.byHour ?? []) : []
        dayChart.scannedAt = report.scannedAt
        dayChart.weeklyQuotaUsedPercent = state.selectedWindow == .day ? nil : weekly?.usedPercent
        dayChart.weeklyQuotaReferenceTotal = state.selectedWindow == .day ? nil : report.byDay.suffix(7).reduce(Int64(0)) { $0 + $1.usage.total }
        dayChart.costSource = state.selectedQuota
        dayChart.costEstimator = state.selectedWindow == .day ? nil : CostEstimator(
            report: report,
            limit: displayLimit,
            monthlyCost: AppSettings.monthlyPlanCost(for: state.selectedQuota),
            paymentStartDay: AppSettings.paymentStartDay(for: state.selectedQuota)
        )
        dayChart.apiEstimate = apiEstimate
        dayChart.isHidden = false
        serviceStatusView.snapshot = state.serviceStatus
        serviceStatusView.isHidden = showsComparisonTable || state.selectedQuota == .claude || state.selectedQuota == .gemini || state.selectedQuota == .api
        sessionsLabel.stringValue = "\(t(.sessions)) \(report.sessions)   \(t(.turns)) \(report.turns)   \(t(.events)) \(report.events)"
        var costParts: [String] = []
        if apiEstimate.hasPricedUsage {
            let label = state.selectedQuota == .api ? t(.externalAPICost) : t(.apiEquivalent)
            costParts.append("\(label) \(displayAPIMoney(apiEstimate.usdValue, source: state.selectedQuota))")
        }
        if let externalAPI, externalAPI.hasData {
            costParts.append("\(t(.externalAPICost)) \(displayAPIMoney(externalAPI.usdValue, source: state.selectedQuota))")
        }
        if !costParts.isEmpty {
            costLabel.stringValue = costParts.joined(separator: "  |  ")
        } else {
            costLabel.stringValue = ""
        }
        updateAccessibilityLabels(report: report, totalReport: totalReport)
        needsLayout = true
        needsDisplay = true
        onPreferredSizeChanged?(preferredPopoverSize)
    }

    func applyLanguage() {
        configureQuotaSegment()
        for (index, option) in WindowOption.allCases.enumerated() {
            segment.setLabel(option.shortTitle, forSegment: index)
        }
        for key in [L10nKey.refresh, .details, .settings, .quit] {
            guard let button = buttonsByKey[key] else { continue }
            styleActionButton(button, titleKey: key)
            button.toolTip = t(key)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        let card = bounds.insetBy(dx: 8, dy: 8)
        NSColor(calibratedWhite: 0.045, alpha: 0.98).setFill()
        NSBezierPath(roundedRect: card, xRadius: 26, yRadius: 26).fill()
        NSColor.white.withAlphaComponent(0.09).setStroke()
        let border = NSBezierPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), xRadius: 26, yRadius: 26)
        border.lineWidth = 1
        border.stroke()
    }

    override func layout() {
        super.layout()
        let targetSize = preferredPopoverSize
        let layoutBounds = NSRect(origin: .zero, size: targetSize)
        if state.selectedQuota == .all {
            layoutComparison(in: layoutBounds)
        } else {
            layoutSinglePlatform(in: layoutBounds)
        }
    }

    private func layoutHeader(in content: NSRect, totalWidth baseTotalWidth: CGFloat, quotaSegmentWidth: CGFloat, usageOffset: CGFloat) {
        let titleX = content.minX + 28
        let minimumTitleWidth: CGFloat = 146
        let maximumTotalWidth = max(baseTotalWidth, content.maxX - titleX - minimumTitleWidth - 12)
        let totalFont = fittedHeaderTotalFont(maxWidth: maximumTotalWidth - 8)
        totalLabel.font = totalFont
        let measuredTotalWidth = measuredTextWidth(totalLabel.stringValue, font: totalFont) + 8
        let totalWidth = min(maximumTotalWidth, max(baseTotalWidth, measuredTotalWidth))
        let totalX = content.maxX - totalWidth
        logoImageView.frame = NSRect(x: content.minX, y: content.minY + 2, width: 22, height: 22)
        let titleWidth = max(0, totalX - titleX - 12)
        titleLabel.frame = NSRect(x: titleX, y: content.minY, width: titleWidth, height: 28)
        totalLabel.frame = NSRect(x: totalX, y: content.minY, width: totalWidth, height: 36)
        detailLabel.frame = NSRect(x: content.maxX - 172, y: content.minY + 37, width: 162, height: 16)
        quotaSegment.frame = NSRect(x: content.minX, y: content.minY + 52, width: quotaSegmentWidth, height: 24)
        usageLabel.frame = NSRect(x: content.minX + usageOffset, y: content.minY + 55, width: content.width - usageOffset, height: 16)
        segment.frame = NSRect(x: content.minX, y: content.minY + 82, width: content.width, height: 30)
        usRelayStatusView.frame = NSRect(x: content.minX, y: content.minY + 118, width: content.width, height: 28)
    }

    private func fittedHeaderTotalFont(maxWidth: CGFloat) -> NSFont {
        var size: CGFloat = 28
        while size > 21 {
            let font = NSFont.monospacedDigitSystemFont(ofSize: size, weight: .bold)
            if measuredTextWidth(totalLabel.stringValue, font: font) <= maxWidth {
                return font
            }
            size -= 0.5
        }
        return .monospacedDigitSystemFont(ofSize: size, weight: .bold)
    }

    private func measuredTextWidth(_ text: String, font: NSFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    private func headerUsageSummary(input: Int64, output: Int64) -> String {
        switch AppLanguage.current {
        case .chinese:
            return "入 \(compactDashboardMetric(input)) · 出 \(compactDashboardMetric(output))"
        case .traditionalChinese:
            return "入 \(compactDashboardMetric(input)) · 出 \(compactDashboardMetric(output))"
        case .japanese:
            return "入 \(compactDashboardMetric(input)) · 出 \(compactDashboardMetric(output))"
        default:
            return "\(compactDashboardMetric(input)) \(t(.inShort)) · \(compactDashboardMetric(output)) \(t(.outShort))"
        }
    }

    private func headerTotalSummary(_ value: Int64) -> String {
        let double = Double(value)
        switch NumberUnitStyle.effective {
        case .english:
            if value >= 1_000_000_000 { return String(format: "%.1fB", double / 1_000_000_000) }
        case .chinese:
            if value >= 100_000_000 { return String(format: "%.1f亿", double / 100_000_000) }
        }
        return compactDashboardTotal(value)
    }

    private func layoutComparison(in layoutBounds: NSRect) {
        let content = layoutBounds.insetBy(dx: 28, dy: 24)
        let sourceWidth = quotaSelectorWidth
        layoutHeader(in: content, totalWidth: 132, quotaSegmentWidth: sourceWidth, usageOffset: sourceWidth + 12)

        let tableY = content.minY + 128 + usRelayRowHeight
        platformQuotaView.frame = NSRect(x: content.minX, y: tableY, width: content.width, height: platformQuotaView.preferredHeight)
        primaryRing.frame = .zero
        weeklyRing.frame = .zero
        cacheRing.frame = .zero
        apiUsageMetrics.frame = .zero
        primaryBullet.frame = .zero
        weeklyBullet.frame = .zero
        cacheBullet.frame = .zero

        let infoWidth = content.width
        let chartY = platformQuotaView.frame.maxY + 10
        dayChart.frame = NSRect(x: content.minX, y: chartY, width: content.width, height: 96)
        sessionsLabel.frame = NSRect(x: content.minX, y: dayChart.frame.maxY + 10, width: infoWidth, height: 18)
        costLabel.frame = NSRect(x: content.minX, y: sessionsLabel.frame.maxY + 6, width: infoWidth, height: 16)
        refreshLabel.frame = NSRect(x: content.minX, y: costLabel.frame.maxY + 6, width: infoWidth, height: 18)
        buttonsStack.frame = NSRect(x: content.minX, y: refreshLabel.frame.maxY + 8, width: content.width, height: 28)
        serviceStatusView.frame = .zero
        platformQuotaView.needsDisplay = true
    }

    private func layoutSinglePlatform(in layoutBounds: NSRect) {
        let content = layoutBounds.insetBy(dx: 28, dy: 24)
        let sourceWidth = quotaSelectorWidth
        layoutHeader(in: content, totalWidth: 132, quotaSegmentWidth: sourceWidth, usageOffset: sourceWidth + 12)

        platformQuotaView.frame = .zero
        let ringY = content.minY + 132 + usRelayRowHeight
        let ringW = (content.width - 24) / 3
        let usesLocalMetricsCard = state.selectedQuota == .api
        if usesLocalMetricsCard {
            primaryRing.frame = .zero
            weeklyRing.frame = .zero
            primaryBullet.frame = .zero
            weeklyBullet.frame = .zero
            cacheBullet.frame = .zero
            cacheRing.frame = .zero
            apiUsageMetrics.frame = NSRect(x: content.minX, y: ringY + 6, width: content.width, height: 106)
        } else if QuotaDisplayStyle.current == .bullet {
            apiUsageMetrics.frame = .zero
            let rowH: CGFloat = 40
            let rowGap: CGFloat = 8
            primaryRing.frame = .zero
            weeklyRing.frame = .zero
            cacheRing.frame = .zero
            primaryBullet.frame = NSRect(x: content.minX, y: ringY + 2, width: content.width, height: rowH)
            weeklyBullet.frame = NSRect(x: content.minX, y: ringY + 2 + rowH + rowGap, width: content.width, height: rowH)
            cacheBullet.frame = NSRect(x: content.minX, y: ringY + 2 + (rowH + rowGap) * 2, width: content.width, height: rowH)
        } else {
            apiUsageMetrics.frame = .zero
            primaryRing.frame = NSRect(x: content.minX, y: ringY, width: ringW, height: 136)
            weeklyRing.frame = NSRect(x: content.minX + ringW + 12, y: ringY, width: ringW, height: 136)
            cacheRing.frame = NSRect(x: content.minX + (ringW + 12) * 2, y: ringY, width: ringW, height: 136)
            primaryBullet.frame = .zero
            weeklyBullet.frame = .zero
            cacheBullet.frame = .zero
        }

        let statsY = usesLocalMetricsCard ? apiUsageMetrics.frame.maxY + 16 : ringY + 154
        buttonsStack.frame = NSRect(x: content.minX, y: content.maxY - 36, width: content.width, height: 28)
        let showsStatus = state.selectedQuota != .claude && state.selectedQuota != .gemini && state.selectedQuota != .api
        let chipGap: CGFloat = 10
        let maxChipWidth = min(136, max(108, content.width * 0.36))
        let chipWidth = showsStatus ? serviceStatusView.preferredWidth(maxWidth: maxChipWidth) : 0
        let infoWidth = showsStatus ? max(120, content.width - chipWidth - chipGap) : content.width
        refreshLabel.frame = NSRect(x: content.minX, y: buttonsStack.frame.minY - 24, width: infoWidth, height: 18)
        costLabel.frame = NSRect(x: content.minX, y: refreshLabel.frame.minY - 20, width: infoWidth, height: 16)
        sessionsLabel.frame = NSRect(x: content.minX, y: costLabel.frame.minY - 22, width: infoWidth, height: 18)
        if showsStatus {
            let chipHeight: CGFloat = 24
            let chipX = content.maxX - chipWidth
            let chipY = sessionsLabel.frame.minY + max(0, (refreshLabel.frame.maxY - sessionsLabel.frame.minY - chipHeight) / 2)
            serviceStatusView.frame = NSRect(x: chipX, y: chipY, width: chipWidth, height: chipHeight)
        } else {
            serviceStatusView.frame = .zero
        }
        let chartBottom = sessionsLabel.frame.minY
        dayChart.frame = NSRect(x: content.minX, y: statsY, width: content.width, height: max(72, chartBottom - statsY - 12))
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !platformQuotaView.isHidden,
           platformQuotaView.frame.contains(point) {
            let localPoint = convert(point, to: platformQuotaView)
            if let target = platformQuotaView.statusTarget(at: localPoint) {
                onOpenPlatformStatus?(target)
                return
            }
        }
        if !serviceStatusView.isHidden,
           serviceStatusView.frame.insetBy(dx: -2, dy: -2).contains(point) {
            onOpenCodexStatus?()
            return
        }
        super.mouseDown(with: event)
    }

    private func setup() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        logoImageView.image = NSImage(named: "LogoHeader")
        logoImageView.imageScaling = .scaleProportionallyUpOrDown
        addSubview(logoImageView)

        [titleLabel, totalLabel, detailLabel, usageLabel, refreshLabel, sessionsLabel, costLabel].forEach {
            $0.isBezeled = false
            $0.drawsBackground = false
            $0.isEditable = false
            $0.isSelectable = false
            addSubview($0)
        }

        titleLabel.font = .systemFont(ofSize: 20, weight: .bold)
        titleLabel.textColor = .white
        titleLabel.usesSingleLineMode = true
        titleLabel.lineBreakMode = .byTruncatingTail
        totalLabel.font = .monospacedDigitSystemFont(ofSize: 28, weight: .bold)
        totalLabel.alignment = .right
        totalLabel.textColor = NSColor.systemGreen
        totalLabel.usesSingleLineMode = true
        totalLabel.lineBreakMode = .byTruncatingHead
        detailLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        detailLabel.alignment = .right
        detailLabel.textColor = NSColor.white.withAlphaComponent(0.58)
        detailLabel.usesSingleLineMode = true
        detailLabel.lineBreakMode = .byTruncatingTail
        usageLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        usageLabel.alignment = .right
        usageLabel.textColor = NSColor.white.withAlphaComponent(0.52)
        usageLabel.usesSingleLineMode = true
        usageLabel.lineBreakMode = .byTruncatingMiddle
        refreshLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        refreshLabel.textColor = NSColor.white.withAlphaComponent(0.50)
        refreshLabel.usesSingleLineMode = true
        refreshLabel.lineBreakMode = .byTruncatingMiddle
        sessionsLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        sessionsLabel.textColor = NSColor.white.withAlphaComponent(0.56)
        sessionsLabel.usesSingleLineMode = true
        sessionsLabel.lineBreakMode = .byTruncatingTail
        costLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        costLabel.textColor = NSColor.systemTeal.withAlphaComponent(0.88)
        costLabel.usesSingleLineMode = true
        costLabel.lineBreakMode = .byTruncatingTail

        quotaSegment.target = self
        quotaSegment.action = #selector(quotaSegmentChanged)
        quotaSegment.segmentStyle = .rounded
        addSubview(quotaSegment)

        segment.target = self
        segment.action = #selector(segmentChanged)
        segment.segmentStyle = .rounded
        segment.toolTip = t(.usageWindow)
        addSubview(segment)

        [primaryRing, weeklyRing, primaryBullet, weeklyBullet, cacheBullet, cacheRing, apiUsageMetrics, platformQuotaView, serviceStatusView, usRelayStatusView].forEach { addSubview($0) }
        refreshUSRelayHours()
        serviceStatusView.toolTip = "Open OpenAI Status"

        buttonsStack.orientation = .horizontal
        buttonsStack.spacing = 8
        buttonsStack.distribution = .fillEqually
        addSubview(buttonsStack)
        addButton(.refresh, action: #selector(refreshTapped))
        addButton(.details, action: #selector(detailsTapped))
        addButton(.settings, action: #selector(settingsTapped))
        addButton(.quit, action: #selector(quitTapped))

        // The chart draws its rich hover card outside its own bounds. Keep it above
        // the action controls so the card is not painted over by the button stack.
        addSubview(dayChart, positioned: .above, relativeTo: nil)
        applyLanguage()
    }

    private func addButton(_ titleKey: L10nKey, action: Selector) {
        let button = NSButton(title: t(titleKey), target: self, action: action)
        button.bezelStyle = .rounded
        button.imagePosition = .imageLeading
        styleActionButton(button, titleKey: titleKey)
        buttonsByKey[titleKey] = button
        buttonsStack.addArrangedSubview(button)
    }

    private func styleActionButton(_ button: NSButton, titleKey: L10nKey) {
        let font = NSFont.systemFont(ofSize: 12, weight: .semibold)
        let title = t(titleKey)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: NSColor.white.withAlphaComponent(0.90)
        ]
        button.font = font
        button.title = title
        button.attributedTitle = NSAttributedString(string: title, attributes: attributes)
        button.attributedAlternateTitle = NSAttributedString(string: title, attributes: attributes)
        button.image = symbolImage(for: titleKey)
        button.bezelColor = NSColor.white.withAlphaComponent(0.16)
        button.contentTintColor = NSColor.white.withAlphaComponent(0.90)
        button.toolTip = title
    }

    private func symbolImage(for key: L10nKey) -> NSImage? {
        let name: String
        switch key {
        case .refresh:
            name = "arrow.clockwise"
        case .details:
            name = "chart.bar"
        case .settings:
            name = "gearshape"
        case .logs:
            name = "folder"
        case .quit:
            name = "power"
        default:
            return nil
        }
        let image = NSImage(systemSymbolName: name, accessibilityDescription: t(key))
        image?.isTemplate = true
        return image
    }

    private func updateAccessibilityLabels(report: TokenReport, totalReport: TokenReport) {
        titleLabel.setAccessibilityLabel("AI Token Meter")
        totalLabel.setAccessibilityLabel("\(t(.total)) \(headerTotalSummary(totalReport.usage.total))")
        usageLabel.setAccessibilityLabel("\(t(.input)) \(compactDashboardMetric(report.usage.input)), \(t(.output)) \(compactDashboardMetric(report.usage.output))")
        sessionsLabel.setAccessibilityLabel(sessionsLabel.stringValue)
        refreshLabel.setAccessibilityLabel(refreshLabel.stringValue)
        quotaSegment.setAccessibilityLabel(t(.quotaViews))
        segment.setAccessibilityLabel(t(.usageWindow))
    }

    private func displayedRemainingPercent(_ window: RateWindow?, target: QuotaViewOption) -> Double {
        guard let window else {
            return -1
        }
        return window.remainingPercent
    }

    private func displayedRemainingColor(_ window: RateWindow?, target: QuotaViewOption, percent: Double) -> NSColor {
        return colorForRemaining(percent: percent)
    }

    private func dataUpdatedText(_ capturedAt: Date?) -> String {
        guard let capturedAt else { return "--" }
        let seconds = -capturedAt.timeIntervalSinceNow
        if seconds < 60 { return "刚刚" }
        return "\(relative(capturedAt).replacingOccurrences(of: " ago", with: ""))前"
    }

    private func missingQuotaSubtitle(for target: QuotaViewOption) -> String {
        target == .claude ? t(.claudeStatuslineRequired) : "\(t(.reset)) --"
    }

    private func shortenedGeminiModelLabel(_ value: String) -> String {
        var name = value.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.hasPrefix("google/") {
            name = String(name.dropFirst("google/".count))
        }
        for suffix in ["-tiered-xhigh", "-tiered-high", "-tiered-medium", "-tiered-low", "-xhigh", "-high", "-medium", "-low"] where name.hasSuffix(suffix) {
            name = String(name.dropLast(suffix.count))
            break
        }
        if name.count <= 16 { return name }
        return String(name.prefix(15)) + "…"
    }

    private func shortenedLimitName(_ value: String) -> String {
        if value.count <= 31 {
            return value
        }
        if let openParen = value.firstIndex(of: "(") {
            let prefix = String(value[..<openParen]).trimmingCharacters(in: .whitespaces)
            if prefix.count <= 28 {
                return prefix
            }
        }
        return String(value.prefix(28)) + "..."
    }

    private func selectedLimit(from limits: [LiveRateLimit], quota: QuotaViewOption) -> LiveRateLimit? {
        if let exact = limits.first(where: { $0.id == quota.liveLimitID }) {
            return exact
        }
        return nil
    }

    private func displayName(for limit: LiveRateLimit) -> String {
        limit.id == "codex" ? "Codex quota" : shortenedLimitName(limit.name)
    }

    @objc private func segmentChanged() {
        let index = segment.selectedSegment
        guard index >= 0, index < WindowOption.allCases.count else { return }
        onWindowChanged?(WindowOption.allCases[index])
    }

    @objc private func quotaSegmentChanged() {
        let index = quotaSegment.selectedSegment
        guard index >= 0, index < quotaOptions.count else { return }
        onQuotaChanged?(quotaOptions[index])
    }

    private var quotaSelectorWidth: CGFloat {
        min(248, max(72, CGFloat(quotaOptions.count) * 54))
    }

    private func configureQuotaSegment() {
        let options = QuotaViewOption.visibleSelectorOptions
        quotaOptions = options
        if quotaSegment.segmentCount != options.count {
            quotaSegment.segmentCount = options.count
        }
        for (index, option) in options.enumerated() {
            quotaSegment.setLabel(option.shortTitle, forSegment: index)
        }
    }

    @objc private func refreshTapped() { onRefresh?() }
    @objc private func detailsTapped() { onOpenDetails?() }
    @objc private func settingsTapped() { onOpenSettings?() }
    @objc private func quitTapped() { onQuit?() }

    private func colorFor(percent: Double) -> NSColor {
        if percent >= 85 { return .systemRed }
        if percent >= 65 { return .systemOrange }
        return .systemGreen
    }

    private func colorForRemaining(percent: Double) -> NSColor {
        if percent < 0 { return NSColor.white.withAlphaComponent(0.28) }
        if percent <= 15 { return .systemRed }
        if percent <= 35 { return .systemOrange }
        return .systemGreen
    }

    private func remainingComparison(for window: RateWindow?) -> RingRemainingComparison? {
        guard let window,
              let comparison = paceComparison(for: window) else {
            return nil
        }
        return RingRemainingComparison(
            expectedRemainingPercent: max(0, min(100, 100 - comparison.progressPercent)),
            actualRemainingPercent: window.remainingPercent,
            status: comparison.status
        )
    }
}

final class DashboardViewController: NSViewController {
    let dashboardView = DashboardView(frame: NSRect(origin: .zero, size: DashboardView.idealSize))

    override func loadView() {
        dashboardView.frame = NSRect(origin: .zero, size: DashboardView.idealSize)
        view = dashboardView
        preferredContentSize = DashboardView.idealSize
    }

    func setDashboardSize(_ size: NSSize) {
        view.frame = NSRect(origin: .zero, size: size)
        dashboardView.frame = NSRect(origin: .zero, size: size)
        preferredContentSize = size
    }
}
