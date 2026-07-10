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
            label: "5H",
            remaining: snapshot.fiveHour.remainingPercent,
            color: NSColor(calibratedRed: 0.96, green: 0.49, blue: 0.08, alpha: 1),
            y: petRect.maxY + 4
        )
        drawBar(
            label: "W",
            remaining: snapshot.weekly.remainingPercent,
            color: NSColor(calibratedRed: 0.55, green: 0.36, blue: 0.96, alpha: 1),
            y: petRect.maxY + 27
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

    private func drawBar(label: String, remaining: Double, color: NSColor, y: CGFloat) {
        let labelWidth: CGFloat = label == "5H" ? 25 : 19
        let labelRect = NSRect(x: 1, y: y, width: labelWidth, height: 18)
        let barRect = NSRect(x: labelRect.maxX + 3, y: y + 2, width: bounds.width - labelRect.maxX - 5, height: 14)

        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.5)
        shadow.shadowBlurRadius = 3
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        NSGraphicsContext.saveGraphicsState()
        shadow.set()

        NSColor.black.withAlphaComponent(0.72).setFill()
        NSBezierPath(roundedRect: barRect, xRadius: 5, yRadius: 5).fill()
        let inner = barRect.insetBy(dx: 2, dy: 2)
        NSColor.white.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: inner, xRadius: 3, yRadius: 3).fill()
        let fillWidth = inner.width * CGFloat(max(0, min(100, remaining)) / 100)
        if fillWidth > 0.5 {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: inner.minX, y: inner.minY, width: fillWidth, height: inner.height), xRadius: 3, yRadius: 3).fill()
        }
        NSGraphicsContext.restoreGraphicsState()

        let labelAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: label == "5H" ? 11 : 12, weight: .heavy),
            .foregroundColor: color,
            .strokeColor: NSColor.black.withAlphaComponent(0.9),
            .strokeWidth: -2.5
        ]
        NSAttributedString(string: label, attributes: labelAttributes).draw(in: labelRect)

        let percent = "\(Int(remaining.rounded()))%"
        let percentAttributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 8, weight: .bold),
            .foregroundColor: NSColor.white.withAlphaComponent(0.92)
        ]
        let percentText = NSAttributedString(string: percent, attributes: percentAttributes)
        percentText.draw(at: NSPoint(x: barRect.midX - percentText.size().width / 2, y: barRect.minY + 2))
    }
}
