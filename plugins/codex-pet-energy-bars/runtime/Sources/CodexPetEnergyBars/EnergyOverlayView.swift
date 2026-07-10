import AppKit

final class EnergyOverlayView: NSView {
    var snapshot: QuotaSnapshot? { didSet { needsDisplay = true } }
    var petSize = NSSize(width: 113, height: 123) { didSet { needsDisplay = true } }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard let snapshot else { return }

        let petRect = NSRect(
            x: OverlayGeometry.sidePadding,
            y: 0,
            width: petSize.width,
            height: petSize.height
        )
        drawMood(level: snapshot.energyLevel, in: petRect)
        drawBar(
            title: "W · 周额度",
            remaining: snapshot.weekly.remainingPercent,
            color: NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1),
            column: 0,
            y: petRect.maxY + 2
        )
        drawBar(
            title: "5H · 5小时",
            remaining: snapshot.fiveHour.remainingPercent,
            color: NSColor(calibratedRed: 0.96, green: 0.49, blue: 0.08, alpha: 1),
            column: 1,
            y: petRect.maxY + 2
        )
    }

    private func drawMood(level: EnergyLevel, in rect: NSRect) {
        if level.veilOpacity > 0 {
            NSColor(calibratedRed: 0.18, green: 0.25, blue: 0.38, alpha: level.veilOpacity).setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 2, dy: 1), xRadius: 16, yRadius: 16).fill()
        }
        guard let glyph = level.moodGlyph, level != .energized else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: level == .steady ? 13 : 15, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.86),
            .strokeColor: NSColor.black.withAlphaComponent(0.65),
            .strokeWidth: -2.2
        ]
        let text = NSAttributedString(string: glyph, attributes: attributes)
        text.draw(at: NSPoint(x: rect.maxX - text.size().width - 7, y: rect.maxY - 24))
    }

    private func drawBar(title: String, remaining: Double, color: NSColor, column: Int, y: CGFloat) {
        let outerMargin: CGFloat = 1
        let gap: CGFloat = 5
        let columnWidth = (bounds.width - outerMargin * 2 - gap) / 2
        let x = outerMargin + CGFloat(column) * (columnWidth + gap)
        let titleRect = NSRect(x: x, y: y + 12, width: columnWidth, height: 11)
        let barRect = NSRect(x: x, y: y + 1, width: columnWidth, height: 9)

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = 2
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()

        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: barRect, xRadius: 3.5, yRadius: 3.5).fill()
        let inner = barRect.insetBy(dx: 1.5, dy: 1.5)
        NSColor.white.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: inner, xRadius: 2, yRadius: 2).fill()
        let fillWidth = inner.width * CGFloat(max(0, min(100, remaining)) / 100)
        if fillWidth > 0.5 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: fillWidth, height: inner.height), xRadius: 2, yRadius: 2).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        let titleAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 8, weight: .bold),
            .foregroundColor: color,
            .strokeColor: NSColor.black.withAlphaComponent(0.9),
            .strokeWidth: -2
        ]
        NSAttributedString(string: title, attributes: titleAttributes).draw(in: titleRect)

        let percent = "\(Int(remaining.rounded()))%"
        let percentAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 6.5, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        let percentText = NSAttributedString(string: percent, attributes: percentAttributes)
        percentText.draw(at: NSPoint(x: barRect.midX - percentText.size().width / 2, y: barRect.minY + 0.5))
    }
}
