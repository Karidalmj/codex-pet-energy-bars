import AppKit
import Foundation

enum PreviewRenderer {
    static func render(to outputURL: URL) throws {
        let petURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".codex/pets/xiaoling/spritesheet.webp")
        let spriteSheet = NSImage(contentsOf: petURL)
        let cardSize = NSSize(width: 145, height: 205)
        let levels: [(Double, String)] = [
            (90, "Energized"), (70, "Steady"), (50, "Tired"),
            (30, "Drained"), (10, "Exhausted")
        ]
        let canvas = NSImage(size: NSSize(width: cardSize.width * CGFloat(levels.count), height: cardSize.height))

        canvas.lockFocus()
        NSColor(calibratedWhite: 0.055, alpha: 1).setFill()
        NSRect(origin: .zero, size: canvas.size).fill()

        for (index, item) in levels.enumerated() {
            let origin = NSPoint(x: CGFloat(index) * cardSize.width, y: 0)
            let card = NSRect(x: origin.x + 4, y: 5, width: cardSize.width - 8, height: cardSize.height - 10)
            NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
            NSBezierPath(roundedRect: card, xRadius: 13, yRadius: 13).fill()

            let petRect = NSRect(x: origin.x + 16, y: 24, width: 113, height: 123)
            if let spriteSheet {
                let cellWidth = spriteSheet.size.width / 8
                let cellHeight = spriteSheet.size.height / 11
                let source = NSRect(x: 0, y: spriteSheet.size.height - cellHeight, width: cellWidth, height: cellHeight)
                spriteSheet.draw(in: petRect, from: source, operation: .sourceOver, fraction: 1)
            } else {
                NSColor(calibratedWhite: 0.3, alpha: 1).setFill()
                NSBezierPath(ovalIn: petRect.insetBy(dx: 18, dy: 8)).fill()
            }

            let view = EnergyOverlayView(frame: NSRect(x: 0, y: 0, width: 133, height: 172))
            view.petSize = NSSize(width: 113, height: 123)
            view.snapshot = QuotaSnapshot(
                fiveHour: QuotaWindow(usedPercent: 100 - item.0, windowDurationMins: 300, resetsAt: nil),
                weekly: QuotaWindow(usedPercent: 37, windowDurationMins: 10080, resetsAt: nil),
                fetchedAt: Date()
            )
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                let overlay = NSImage(size: view.bounds.size)
                overlay.addRepresentation(rep)
                overlay.draw(at: NSPoint(x: origin.x + 6, y: 24), from: .zero, operation: .sourceOver, fraction: 1)
            }

            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: NSColor.white.withAlphaComponent(0.82)
            ]
            let name = NSAttributedString(string: item.1, attributes: attributes)
            name.draw(at: NSPoint(x: origin.x + (cardSize.width - name.size().width) / 2, y: 8))
        }
        canvas.unlockFocus()

        guard
            let tiff = canvas.tiffRepresentation,
            let bitmap = NSBitmapImageRep(data: tiff),
            let png = bitmap.representation(using: .png, properties: [:])
        else {
            throw QuotaError.invalidResponse("Could not render preview image")
        }
        try png.write(to: outputURL)
    }
}
