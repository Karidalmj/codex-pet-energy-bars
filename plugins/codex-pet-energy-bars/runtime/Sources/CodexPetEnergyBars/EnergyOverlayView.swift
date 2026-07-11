import AppKit

final class EnergyOverlayView: NSView {
    var snapshot: QuotaSnapshot? { didSet { needsDisplay = true } }
    var dailyTokens: Int64? { didSet { needsDisplay = true } }
    var petSize = NSSize(width: 113, height: 123) { didSet { needsDisplay = true } }
    var colorConfiguration = EnergyColorConfiguration.load() { didSet { needsDisplay = true } }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let petRect = NSRect(
            x: OverlayGeometry.sidePadding,
            y: OverlayGeometry.footerHeight,
            width: petSize.width,
            height: petSize.height
        )
        drawFooter()
        drawBar(
            title: "W",
            remaining: snapshot?.weekly.remainingPercent,
            color: colorConfiguration.weeklyColor,
            column: 0,
            y: petRect.maxY + 2
        )
        drawBar(
            title: "5H",
            remaining: snapshot?.fiveHour.remainingPercent,
            color: colorConfiguration.fiveHourColor,
            column: 1,
            y: petRect.maxY + 2
        )
    }

    private func drawFooter() {
        let outerMargin: CGFloat = 2
        let gap: CGFloat = 5
        let columnWidth = (bounds.width - outerMargin * 2 - gap) / 2
        let leftRect = NSRect(
            x: outerMargin,
            y: 3,
            width: columnWidth,
            height: OverlayGeometry.footerHeight - 4
        )
        let rightRect = NSRect(
            x: outerMargin + columnWidth + gap,
            y: 3,
            width: columnWidth,
            height: OverlayGeometry.footerHeight - 4
        )

        drawFooterText(
            UsageFooterFormatter.dailyTokensText(dailyTokens),
            color: colorConfiguration.weeklyColor,
            alignment: .left,
            in: leftRect
        )
        drawFooterText(
            UsageFooterFormatter.fiveHourResetText(snapshot?.fiveHour.resetsAt),
            color: colorConfiguration.fiveHourColor,
            alignment: .right,
            in: rightRect
        )
    }

    private func drawFooterText(
        _ text: String,
        color: NSColor,
        alignment: NSTextAlignment,
        in rect: NSRect
    ) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        paragraph.lineBreakMode = .byClipping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 6.5, weight: .bold),
            .foregroundColor: color,
            .strokeColor: NSColor.black.withAlphaComponent(0.9),
            .strokeWidth: -1.8,
            .paragraphStyle: paragraph
        ]
        NSAttributedString(string: text, attributes: attributes).draw(in: rect)
    }

    private func drawBar(title: String, remaining: Double?, color: NSColor, column: Int, y: CGFloat) {
        let outerMargin: CGFloat = 1
        let gap: CGFloat = 5
        let columnWidth = (bounds.width - outerMargin * 2 - gap) / 2
        let x = outerMargin + CGFloat(column) * (columnWidth + gap)
        let titleRect = NSRect(x: x, y: y + 12, width: columnWidth, height: 11)
        let barRect = NSRect(x: x, y: y + 1, width: columnWidth, height: 9)

        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: barRect, xRadius: 3.5, yRadius: 3.5).fill()
        let inner = barRect.insetBy(dx: 1.5, dy: 1.5)
        NSColor.white.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: inner, xRadius: 2, yRadius: 2).fill()
        let fillWidth = inner.width * CGFloat(max(0, min(100, remaining ?? 0)) / 100)
        if remaining != nil, fillWidth > 0.5 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: fillWidth, height: inner.height), xRadius: 2, yRadius: 2).fill()
        }
        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8, weight: .bold),
            .foregroundColor: color,
            .strokeColor: NSColor.black.withAlphaComponent(0.9),
            .strokeWidth: -2
        ]
        NSAttributedString(string: title, attributes: titleAttributes).draw(in: titleRect)

        let percent = remaining.map { "\(Int($0.rounded()))%" } ?? "—"
        let percentAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 6.5, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        let percentText = NSAttributedString(string: percent, attributes: percentAttributes)
        percentText.draw(at: NSPoint(x: barRect.midX - percentText.size().width / 2, y: barRect.minY + 0.5))
    }
}
