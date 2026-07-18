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

struct CodexWindowSnapshot: Equatable {
    let id: CGWindowID
    let ownerName: String
    let name: String
    let layer: Int
    let bounds: NSRect
}

final class CodexStateReader {
    private struct RootTracking {
        let offset: NSPoint
        let size: NSSize
    }

    static let stateCacheInterval: TimeInterval = 0.25
    let stateURL: URL
    let configURL: URL
    private let windowsProvider: () -> [CodexWindowSnapshot]
    private var cachedRoot: [String: Any]?
    private var nextRootReadAt = Date.distantPast
    private var cachedConfiguredMascotWidth: Double?
    private var nextConfigReadAt = Date.distantPast
    private var rootTrackingByWindowID: [CGWindowID: RootTracking] = [:]

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let home = environment["CODEX_HOME"] ?? NSString(string: "~/.codex").expandingTildeInPath
        stateURL = URL(fileURLWithPath: home).appendingPathComponent(".codex-global-state.json")
        configURL = URL(fileURLWithPath: home).appendingPathComponent("config.toml")
        windowsProvider = Self.liveWindowSnapshots
    }

    init(
        stateURL: URL,
        configURL: URL,
        windowsProvider: @escaping () -> [CodexWindowSnapshot]
    ) {
        self.stateURL = stateURL
        self.configURL = configURL
        self.windowsProvider = windowsProvider
    }

    func read() throws -> PetOverlayState {
        try read(windows: windowsProvider())
    }

    func read(windows: [CodexWindowSnapshot]) throws -> PetOverlayState {
        let root = try rootState()
        let isOpen = root["electron-avatar-overlay-open"] as? Bool ?? false
        guard
            let bounds = root["electron-avatar-overlay-bounds"] as? [String: Any],
            let display = bounds["displayBounds"] as? [String: Any],
            let displayX = Self.number(display["x"]),
            let displayY = Self.number(display["y"]),
            let displayWidth = Self.number(display["width"]),
            let displayHeight = Self.number(display["height"])
        else {
            return PetOverlayState(isOpen: isOpen, anchor: nil)
        }
        let displayBounds = NSRect(
            x: displayX,
            y: displayY,
            width: displayWidth,
            height: displayHeight
        )

        if let legacyAnchor = Self.legacyAnchor(
            from: bounds,
            displayBounds: displayBounds,
            windows: windows
        ) {
            return PetOverlayState(isOpen: isOpen, anchor: legacyAnchor)
        }

        guard
            let storedX = Self.number(bounds["x"]),
            let storedY = Self.number(bounds["y"])
        else {
            return PetOverlayState(isOpen: isOpen, anchor: nil)
        }
        let liveAnchor = Self.currentNativeAnchor(
            storedOrigin: NSPoint(x: storedX, y: storedY),
            displayBounds: displayBounds,
            configuredMascotWidth: nil,
            windows: windows
        )
        let anchor: PetAnchor?
        if let liveAnchor {
            rememberRootTracking(for: liveAnchor, windows: windows)
            anchor = liveAnchor
        } else {
            let configuredWidth = configuredMascotWidth()
            anchor = trackedRootAnchor(
                storedOrigin: NSPoint(x: storedX, y: storedY),
                displayBounds: displayBounds,
                configuredMascotWidth: configuredWidth,
                windows: windows
            ) ?? Self.currentNativeAnchor(
                storedOrigin: NSPoint(x: storedX, y: storedY),
                displayBounds: displayBounds,
                configuredMascotWidth: configuredWidth,
                windows: windows
            )
        }
        return PetOverlayState(isOpen: isOpen, anchor: anchor)
    }

    private func rootState(now: Date = Date()) throws -> [String: Any] {
        if let cachedRoot, now < nextRootReadAt {
            return cachedRoot
        }
        do {
            let data = try Data(contentsOf: stateURL)
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw QuotaError.invalidResponse("Codex global state is not a JSON object")
            }
            cachedRoot = root
            nextRootReadAt = now.addingTimeInterval(Self.stateCacheInterval)
            return root
        } catch {
            // Codex replaces this file atomically. Preserve the last complete
            // snapshot across a transient read gap instead of hiding the row.
            if let cachedRoot {
                nextRootReadAt = now.addingTimeInterval(Self.stateCacheInterval)
                return cachedRoot
            }
            throw error
        }
    }

    private static func legacyAnchor(
        from bounds: [String: Any],
        displayBounds: NSRect,
        windows: [CodexWindowSnapshot]
    ) -> PetAnchor? {
        guard
            let anchor = bounds["anchor"] as? [String: Any],
            let storedAnchorX = number(anchor["x"]),
            let storedAnchorY = number(anchor["y"]),
            let width = number(anchor["width"]),
            let height = number(anchor["height"]),
            let storedWindowX = number(bounds["x"]),
            let storedWindowY = number(bounds["y"]),
            let storedWindowWidth = number(bounds["width"]),
            let storedWindowHeight = number(bounds["height"])
        else { return nil }

        let liveOrigin = livePetWindowOrigin(
            size: NSSize(width: storedWindowWidth, height: storedWindowHeight),
            nearest: NSPoint(x: storedWindowX, y: storedWindowY),
            windows: windows
        )
        let mascot = bounds["mascot"] as? [String: Any]
        let mascotOffset = point(x: mascot?["left"], y: mascot?["top"])
        let resolvedOrigin = resolvedAnchorOrigin(
            storedWindowOrigin: NSPoint(x: storedWindowX, y: storedWindowY),
            storedAnchorOrigin: NSPoint(x: storedAnchorX, y: storedAnchorY),
            mascotOffset: mascotOffset,
            liveWindowOrigin: liveOrigin
        )
        return PetAnchor(
            x: resolvedOrigin.x,
            y: resolvedOrigin.y,
            width: width,
            height: height,
            displayX: displayBounds.origin.x,
            displayY: displayBounds.origin.y,
            displayWidth: displayBounds.width,
            displayHeight: displayBounds.height
        )
    }

    /// Current Codex builds persist only the mascot's top-left position. The
    /// live native windows still expose the mascot effect and its draggable
    /// root. Their shared center and padding recover the exact mascot rect on
    /// every frame, including while the state file lags behind a drag.
    static func currentNativeAnchor(
        storedOrigin: NSPoint,
        displayBounds: NSRect,
        configuredMascotWidth: Double?,
        windows: [CodexWindowSnapshot]
    ) -> PetAnchor? {
        let effects = windows.filter {
            isCodexOwner($0.ownerName) && $0.name == "Codex Pet Mascot Effect"
        }
        let roots = windows.filter {
            isCodexOwner($0.ownerName) && $0.name == "Codex" && $0.layer >= 2
        }

        let pairedCandidates: [(anchor: PetAnchor, score: Double)] = effects.flatMap { effect in
            roots.compactMap { root in
                let verticalCenterDelta = abs(effect.bounds.midY - root.bounds.midY)
                let padding = (effect.bounds.height - root.bounds.height) / 2
                let mascotWidth = effect.bounds.width - padding * 2
                guard
                    verticalCenterDelta <= 4,
                    padding >= 0,
                    mascotWidth >= 24,
                    root.bounds.height >= 24,
                    root.bounds.minX - 4 <= effect.bounds.midX,
                    root.bounds.maxX + 4 >= effect.bounds.midX
                else { return nil }

                let origin = NSPoint(
                    x: effect.bounds.minX + padding,
                    y: effect.bounds.minY + padding
                )
                let anchor = makeAnchor(
                    origin: origin,
                    size: NSSize(width: mascotWidth, height: root.bounds.height),
                    displayBounds: displayBounds
                )
                let score = squaredDistance(origin, storedOrigin) + pow(verticalCenterDelta, 2)
                return (anchor, score)
            }
        }
        if let best = pairedCandidates.min(by: { $0.score < $1.score }) {
            return best.anchor
        }

        // The root-window fallback is stateful and lives on CodexStateReader so
        // it can preserve a stable mascot offset throughout a drag. This final
        // effect-only fallback covers the short interval before the root exists.
        if let width = configuredMascotWidth, width >= 24 {
            if let effect = effects.min(by: {
                squaredDistance($0.bounds.center, storedOrigin) <
                    squaredDistance($1.bounds.center, storedOrigin)
            }) {
                let padding = max(0, (effect.bounds.width - width) / 2)
                let height = effect.bounds.height - padding * 2
                if height >= 24 {
                    return makeAnchor(
                        origin: NSPoint(
                            x: effect.bounds.minX + padding,
                            y: effect.bounds.minY + padding
                        ),
                        size: NSSize(width: width, height: height),
                        displayBounds: displayBounds
                    )
                }
            }
        }
        return nil
    }

    private func trackedRootAnchor(
        storedOrigin: NSPoint,
        displayBounds: NSRect,
        configuredMascotWidth: Double?,
        windows: [CodexWindowSnapshot]
    ) -> PetAnchor? {
        guard let width = configuredMascotWidth, width >= 24 else { return nil }
        let roots = windows.filter {
            ($0.ownerName == "ChatGPT" || $0.ownerName == "Codex") &&
                $0.name == "Codex" &&
                $0.layer >= 2 &&
                $0.bounds.width >= width &&
                $0.bounds.height >= 24
        }
        guard !roots.isEmpty else { return nil }

        if let tracked = roots.compactMap({ root -> (CodexWindowSnapshot, RootTracking)? in
            guard
                let tracking = rootTrackingByWindowID[root.id],
                abs(tracking.size.width - root.bounds.width) <= 3,
                abs(tracking.size.height - root.bounds.height) <= 3
            else { return nil }
            return (root, tracking)
        }).min(by: { lhs, rhs in
            let lhsOrigin = lhs.0.bounds.origin + lhs.1.offset
            let rhsOrigin = rhs.0.bounds.origin + rhs.1.offset
            return Self.squaredDistance(lhsOrigin, storedOrigin) <
                Self.squaredDistance(rhsOrigin, storedOrigin)
        }) {
            return Self.makeAnchor(
                origin: tracked.0.bounds.origin + tracked.1.offset,
                size: NSSize(width: width, height: tracked.0.bounds.height),
                displayBounds: displayBounds
            )
        }

        guard let root = roots.min(by: { lhs, rhs in
            Self.squaredDistance(lhs.bounds.origin, storedOrigin) <
                Self.squaredDistance(rhs.bounds.origin, storedOrigin)
        }) else { return nil }
        let offset = storedOrigin - root.bounds.origin
        guard
            offset.x >= -4,
            offset.x + width <= root.bounds.width + 4,
            offset.y >= -4,
            offset.y <= root.bounds.height + 4
        else { return nil }
        rootTrackingByWindowID[root.id] = RootTracking(offset: offset, size: root.bounds.size)
        return Self.makeAnchor(
            origin: root.bounds.origin + offset,
            size: NSSize(width: width, height: root.bounds.height),
            displayBounds: displayBounds
        )
    }

    private func rememberRootTracking(
        for anchor: PetAnchor,
        windows: [CodexWindowSnapshot]
    ) {
        let anchorOrigin = NSPoint(x: anchor.x, y: anchor.y)
        let roots = windows.filter {
            ($0.ownerName == "ChatGPT" || $0.ownerName == "Codex") &&
                $0.name == "Codex" &&
                $0.layer >= 2 &&
                $0.bounds.contains(NSPoint(x: anchor.x + anchor.width / 2, y: anchor.y + anchor.height / 2))
        }
        guard let root = roots.min(by: {
            Self.squaredDistance($0.bounds.center, anchorOrigin) <
                Self.squaredDistance($1.bounds.center, anchorOrigin)
        }) else { return }
        rootTrackingByWindowID[root.id] = RootTracking(
            offset: anchorOrigin - root.bounds.origin,
            size: root.bounds.size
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

    private static func livePetWindowOrigin(
        size: NSSize,
        nearest storedOrigin: NSPoint,
        windows: [CodexWindowSnapshot]
    ) -> NSPoint? {
        let candidates: [NSPoint] = windows.compactMap { window in
            guard isCodexOwner(window.ownerName) else { return nil }
            guard
                abs(window.bounds.width - size.width) <= 3,
                abs(window.bounds.height - size.height) <= 3
            else { return nil }
            return window.bounds.origin
        }
        return candidates.min { lhs, rhs in
            squaredDistance(lhs, storedOrigin) < squaredDistance(rhs, storedOrigin)
        }
    }

    static func liveWindowSnapshots() -> [CodexWindowSnapshot] {
        guard let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else {
            return []
        }
        return windows.compactMap(windowSnapshot(from:))
    }

    static func liveWindowSnapshot(id: CGWindowID) -> CodexWindowSnapshot? {
        guard
            let windows = CGWindowListCopyWindowInfo(.optionIncludingWindow, id) as? [[String: Any]],
            let window = windows.first
        else { return nil }
        return windowSnapshot(from: window)
    }

    private static func windowSnapshot(from window: [String: Any]) -> CodexWindowSnapshot? {
        guard
            let rawID = window[kCGWindowNumber as String] as? NSNumber,
            let rawBounds = window[kCGWindowBounds as String] as? [String: Any],
            let x = number(rawBounds["X"]),
            let y = number(rawBounds["Y"]),
            let width = number(rawBounds["Width"]),
            let height = number(rawBounds["Height"])
        else { return nil }
        return CodexWindowSnapshot(
            id: rawID.uint32Value,
            ownerName: window[kCGWindowOwnerName as String] as? String ?? "",
            name: window[kCGWindowName as String] as? String ?? "",
            layer: (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0,
            bounds: NSRect(x: x, y: y, width: width, height: height)
        )
    }

    private func configuredMascotWidth(now: Date = Date()) -> Double? {
        if now < nextConfigReadAt {
            return cachedConfiguredMascotWidth
        }
        nextConfigReadAt = now.addingTimeInterval(2)
        cachedConfiguredMascotWidth = nil
        guard let source = try? String(contentsOf: configURL, encoding: .utf8) else { return nil }
        let pattern = #"(?m)^\s*avatar-overlay-mascot-width-px\s*=\s*([0-9]+(?:\.[0-9]+)?)\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let fullRange = NSRange(source.startIndex..<source.endIndex, in: source)
        guard
            let match = regex.firstMatch(in: source, range: fullRange),
            let valueRange = Range(match.range(at: 1), in: source)
        else { return nil }
        let width = Double(source[valueRange])
        cachedConfiguredMascotWidth = width
        return width
    }

    private static func makeAnchor(
        origin: NSPoint,
        size: NSSize,
        displayBounds: NSRect
    ) -> PetAnchor {
        PetAnchor(
            x: origin.x,
            y: origin.y,
            width: size.width,
            height: size.height,
            displayX: displayBounds.origin.x,
            displayY: displayBounds.origin.y,
            displayWidth: displayBounds.width,
            displayHeight: displayBounds.height
        )
    }

    private static func squaredDistance(_ lhs: NSPoint, _ rhs: NSPoint) -> Double {
        pow(lhs.x - rhs.x, 2) + pow(lhs.y - rhs.y, 2)
    }

    private static func isCodexOwner(_ owner: String) -> Bool {
        owner == "ChatGPT" || owner == "Codex"
    }
}

final class CodexPetWindowTracker {
    static let discoveryIntervalFrames = 60
    private var trackedWindowIDs: [CGWindowID] = []
    private var framesUntilDiscovery = 0

    func snapshots() -> [CodexWindowSnapshot] {
        if trackedWindowIDs.isEmpty || framesUntilDiscovery <= 0 {
            return discover()
        }
        framesUntilDiscovery -= 1
        let snapshots = trackedWindowIDs.compactMap(CodexStateReader.liveWindowSnapshot(id:))
        if snapshots.count != trackedWindowIDs.count {
            return discover()
        }
        return snapshots
    }

    static func isPetWindowCandidate(_ window: CodexWindowSnapshot) -> Bool {
        guard
            (window.ownerName == "ChatGPT" || window.ownerName == "Codex"),
            window.layer >= 2,
            window.bounds.width > 0,
            window.bounds.height > 0
        else { return false }
        return true
    }

    private func discover() -> [CodexWindowSnapshot] {
        let allWindows = CodexStateReader.liveWindowSnapshots()
        let candidates = allWindows.filter(Self.isPetWindowCandidate)
        trackedWindowIDs = candidates.map(\.id)
        framesUntilDiscovery = Self.discoveryIntervalFrames
        return candidates
    }
}

private extension NSRect {
    var center: NSPoint { NSPoint(x: midX, y: midY) }
}

private extension NSPoint {
    static func + (lhs: NSPoint, rhs: NSPoint) -> NSPoint {
        NSPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func - (lhs: NSPoint, rhs: NSPoint) -> NSPoint {
        NSPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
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
