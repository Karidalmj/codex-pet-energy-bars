import AppKit
import Foundation

enum PreviewRenderer {
    static func render(to outputURL: URL) throws {
        let spriteSheet = selectedPetSpritesheet().flatMap(NSImage.init(contentsOf:))
        let cardSize = NSSize(width: 133, height: 184)
        let levels: [Double] = [90, 70, 50, 30, 10]
        let canvas = NSImage(size: NSSize(width: cardSize.width * CGFloat(levels.count), height: cardSize.height))

        canvas.lockFocus()
        NSColor(calibratedWhite: 0.055, alpha: 1).setFill()
        NSRect(origin: .zero, size: canvas.size).fill()

        for (index, remaining) in levels.enumerated() {
            let origin = NSPoint(x: CGFloat(index) * cardSize.width, y: 0)
            let card = NSRect(x: origin.x + 4, y: 5, width: cardSize.width - 8, height: cardSize.height - 10)
            NSColor(calibratedWhite: 0.12, alpha: 1).setFill()
            NSBezierPath(roundedRect: card, xRadius: 13, yRadius: 13).fill()

            let overlayOrigin = NSPoint(x: origin.x + 6, y: 6)
            let petRect = NSRect(
                x: origin.x + 10,
                y: overlayOrigin.y + OverlayGeometry.footerHeight,
                width: 113,
                height: 123
            )
            if let spriteSheet {
                let cellWidth = spriteSheet.size.width / 8
                let cellHeight = spriteSheet.size.height / 11
                let source = NSRect(x: 0, y: spriteSheet.size.height - cellHeight, width: cellWidth, height: cellHeight)
                spriteSheet.draw(in: petRect, from: source, operation: .sourceOver, fraction: 1)
            } else {
                NSColor(calibratedWhite: 0.3, alpha: 1).setFill()
                NSBezierPath(ovalIn: petRect.insetBy(dx: 18, dy: 8)).fill()
            }

            let view = EnergyOverlayView(
                frame: NSRect(
                    x: 0,
                    y: 0,
                    width: 121,
                    height: 123 + OverlayGeometry.barsHeight + OverlayGeometry.footerHeight
                )
            )
            view.petSize = NSSize(width: 113, height: 123)
            view.dailyTokens = 423_550_000
            view.snapshot = QuotaSnapshot(
                fiveHour: QuotaWindow(
                    usedPercent: 100 - remaining,
                    windowDurationMins: 300,
                    resetsAt: Date().addingTimeInterval(2 * 60 * 60).timeIntervalSince1970
                ),
                weekly: QuotaWindow(usedPercent: 37, windowDurationMins: 10080, resetsAt: nil),
                fetchedAt: Date()
            )
            if let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: rep)
                let overlay = NSImage(size: view.bounds.size)
                overlay.addRepresentation(rep)
                overlay.draw(at: overlayOrigin, from: .zero, operation: .sourceOver, fraction: 1)
            }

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

    private static func selectedPetSpritesheet(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexHome = URL(
            fileURLWithPath: environment["CODEX_HOME"]
                ?? home.appendingPathComponent(".codex").path
        )
        let configURL = codexHome.appendingPathComponent("config.toml")
        guard let config = try? String(contentsOf: configURL, encoding: .utf8),
              let regex = try? NSRegularExpression(
                  pattern: #"selected-avatar-id\s*=\s*\"custom:([^\"]+)\""#
              ) else { return nil }
        let range = NSRange(config.startIndex..<config.endIndex, in: config)
        guard let match = regex.firstMatch(in: config, range: range),
              let idRange = Range(match.range(at: 1), in: config) else { return nil }

        let petDirectory = codexHome
            .appendingPathComponent("pets", isDirectory: true)
            .appendingPathComponent(String(config[idRange]), isDirectory: true)
        let manifestURL = petDirectory.appendingPathComponent("pet.json")
        let spritesheetPath: String
        if let data = try? Data(contentsOf: manifestURL),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let configuredPath = root["spritesheetPath"] as? String {
            spritesheetPath = configuredPath
        } else {
            spritesheetPath = "spritesheet.webp"
        }
        let candidate = petDirectory.appendingPathComponent(spritesheetPath).standardizedFileURL
        guard candidate.path.hasPrefix(petDirectory.standardizedFileURL.path + "/") else { return nil }
        return candidate
    }
}
