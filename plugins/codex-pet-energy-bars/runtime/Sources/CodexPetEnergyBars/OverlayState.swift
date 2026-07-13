import AppKit
import Foundation

struct PetAnchor: Equatable {
    let x: Double
    let y: Double
    let width: Double
    let height: Double
    let displayX: Double
    let displayY: Double
    let displayWidth: Double
    let displayHeight: Double
}

struct PetOverlayState: Equatable {
    let isOpen: Bool
    let anchor: PetAnchor?
}

struct CodexStateReader {
    let stateURL: URL

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let home = environment["CODEX_HOME"] ?? NSString(string: "~/.codex").expandingTildeInPath
        stateURL = URL(fileURLWithPath: home).appendingPathComponent(".codex-global-state.json")
    }

    func read() throws -> PetOverlayState {
        let data = try Data(contentsOf: stateURL)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw QuotaError.invalidResponse("Codex global state is not a JSON object")
        }
        let isOpen = root["electron-avatar-overlay-open"] as? Bool ?? false
        guard
            let bounds = root["electron-avatar-overlay-bounds"] as? [String: Any],
            let anchor = bounds["anchor"] as? [String: Any],
            let display = bounds["displayBounds"] as? [String: Any],
            let storedAnchorX = Self.number(anchor["x"]),
            let storedAnchorY = Self.number(anchor["y"]),
            let width = Self.number(anchor["width"]),
            let height = Self.number(anchor["height"]),
            let storedWindowX = Self.number(bounds["x"]),
            let storedWindowY = Self.number(bounds["y"]),
            let storedWindowWidth = Self.number(bounds["width"]),
            let storedWindowHeight = Self.number(bounds["height"]),
            let displayX = Self.number(display["x"]),
            let displayY = Self.number(display["y"]),
            let displayWidth = Self.number(display["width"]),
            let displayHeight = Self.number(display["height"])
        else {
            return PetOverlayState(isOpen: isOpen, anchor: nil)
        }
        let liveOrigin = Self.livePetWindowOrigin(
            size: NSSize(width: storedWindowWidth, height: storedWindowHeight),
            nearest: NSPoint(x: storedWindowX, y: storedWindowY)
        )
        let mascot = bounds["mascot"] as? [String: Any]
        let mascotOffset = Self.point(
            x: mascot?["left"],
            y: mascot?["top"]
        )
        let resolvedOrigin = Self.resolvedAnchorOrigin(
            storedWindowOrigin: NSPoint(x: storedWindowX, y: storedWindowY),
            storedAnchorOrigin: NSPoint(x: storedAnchorX, y: storedAnchorY),
            mascotOffset: mascotOffset,
            liveWindowOrigin: liveOrigin
        )
        return PetOverlayState(
            isOpen: isOpen,
            anchor: PetAnchor(
                x: resolvedOrigin.x, y: resolvedOrigin.y, width: width, height: height,
                displayX: displayX, displayY: displayY,
                displayWidth: displayWidth, displayHeight: displayHeight
            )
        )
    }

    /// The mascot offset is stable inside the draggable pet window. Prefer it
    /// over the duplicated absolute anchor, because Codex can persist the
    /// window and anchor fields on adjacent frames while a drag is in flight.
    static func resolvedAnchorOrigin(
        storedWindowOrigin: NSPoint,
        storedAnchorOrigin: NSPoint,
        mascotOffset: NSPoint?,
        liveWindowOrigin: NSPoint?
    ) -> NSPoint {
        let windowOrigin = liveWindowOrigin ?? storedWindowOrigin
        let offset = mascotOffset ?? NSPoint(
            x: storedAnchorOrigin.x - storedWindowOrigin.x,
            y: storedAnchorOrigin.y - storedWindowOrigin.y
        )
        return NSPoint(
            x: windowOrigin.x + offset.x,
            y: windowOrigin.y + offset.y
        )
    }

    private static func point(x: Any?, y: Any?) -> NSPoint? {
        guard let x = number(x), let y = number(y) else { return nil }
        return NSPoint(x: x, y: y)
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String { return Double(value) }
        return nil
    }

    private static func livePetWindowOrigin(size: NSSize, nearest storedOrigin: NSPoint) -> NSPoint? {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        let candidates: [NSPoint] = windows.compactMap { window in
            let owner = window[kCGWindowOwnerName as String] as? String ?? ""
            guard owner == "ChatGPT" || owner == "Codex" else { return nil }
            guard let rawBounds = window[kCGWindowBounds as String] as? [String: Any] else { return nil }
            guard
                let x = number(rawBounds["X"]),
                let y = number(rawBounds["Y"]),
                let width = number(rawBounds["Width"]),
                let height = number(rawBounds["Height"]),
                abs(width - size.width) <= 3,
                abs(height - size.height) <= 3
            else { return nil }
            return NSPoint(x: x, y: y)
        }
        return candidates.min { lhs, rhs in
            let lhsDistance = pow(lhs.x - storedOrigin.x, 2) + pow(lhs.y - storedOrigin.y, 2)
            let rhsDistance = pow(rhs.x - storedOrigin.x, 2) + pow(rhs.y - storedOrigin.y, 2)
            return lhsDistance < rhsDistance
        }
    }
}

enum OverlayGeometry {
    static let sidePadding: CGFloat = 4
    static let barsHeight: CGFloat = 28

    static func panelFrame(for anchor: PetAnchor) -> NSRect {
        let width = CGFloat(anchor.width) + sidePadding * 2
        let height = CGFloat(anchor.height) + barsHeight
        let x = CGFloat(anchor.x) - sidePadding

        // Electron stores screen coordinates from the top-left. AppKit stores them
        // from the bottom-left, so preserve the pet's lower edge and grow upward.
        let petBottom = CGFloat(anchor.displayY + anchor.displayHeight - anchor.y - anchor.height)
        return NSRect(x: x, y: petBottom, width: width, height: height)
    }
}
