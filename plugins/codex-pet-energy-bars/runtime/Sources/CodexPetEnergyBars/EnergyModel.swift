import Foundation

struct QuotaWindow: Equatable, Codable {
    let usedPercent: Double
    let windowDurationMins: Int
    let resetsAt: TimeInterval?

    var remainingPercent: Double {
        max(0, min(100, 100 - usedPercent))
    }
}

struct QuotaSnapshot: Equatable, Codable {
    let fiveHour: QuotaWindow
    let weekly: QuotaWindow
    let fetchedAt: Date

    var energyLevel: EnergyLevel {
        EnergyLevel(remainingPercent: fiveHour.remainingPercent)
    }

    func isFresh(at now: Date = Date(), maxAge: TimeInterval) -> Bool {
        now.timeIntervalSince(fetchedAt) < maxAge
    }

    func representsSameWindows(as other: QuotaSnapshot) -> Bool {
        fiveHour.resetsAt == other.fiveHour.resetsAt
            && weekly.resetsAt == other.weekly.resetsAt
    }

    func doesNotRegress(from other: QuotaSnapshot) -> Bool {
        fiveHour.usedPercent >= other.fiveHour.usedPercent
            && weekly.usedPercent >= other.weekly.usedPercent
    }
}

enum EnergyLevel: Int, CaseIterable, Codable {
    case exhausted = 1
    case drained = 2
    case tired = 3
    case steady = 4
    case energized = 5

    init(remainingPercent: Double) {
        switch remainingPercent {
        case 80...: self = .energized
        case 60..<80: self = .steady
        case 40..<60: self = .tired
        case 20..<40: self = .drained
        default: self = .exhausted
        }
    }

    var name: String {
        switch self {
        case .energized: "Energized"
        case .steady: "Steady"
        case .tired: "Tired"
        case .drained: "Drained"
        case .exhausted: "Exhausted"
        }
    }

}

enum QuotaParser {
    static func snapshot(from response: [String: Any], now: Date = Date()) throws -> QuotaSnapshot {
        guard
            let result = response["result"] as? [String: Any],
            let limits = codexLimits(from: result),
            let primary = limits["primary"] as? [String: Any],
            let secondary = limits["secondary"] as? [String: Any]
        else {
            throw QuotaError.invalidResponse("Missing Codex primary or secondary rate-limit window")
        }

        let primaryWindow = try parseWindow(primary, name: "primary")
        let secondaryWindow = try parseWindow(secondary, name: "secondary")

        let fiveHour: QuotaWindow
        let weekly: QuotaWindow
        if primaryWindow.windowDurationMins <= secondaryWindow.windowDurationMins {
            fiveHour = primaryWindow
            weekly = secondaryWindow
        } else {
            fiveHour = secondaryWindow
            weekly = primaryWindow
        }

        return QuotaSnapshot(fiveHour: fiveHour, weekly: weekly, fetchedAt: now)
    }

    /// Codex Settings renders only the root `rateLimits` snapshot. Do the same:
    /// a keyed bucket can be refreshed on a different cadence and briefly
    /// disagree with the visible Settings UI.
    private static func codexLimits(from result: [String: Any]) -> [String: Any]? {
        if let root = result["rateLimits"] as? [String: Any] {
            if let limitID = root["limitId"] as? String {
                if limitID == "codex" {
                    return root
                }
            } else {
                return root
            }
        }
        return nil
    }

    private static func parseWindow(_ value: [String: Any], name: String) throws -> QuotaWindow {
        guard
            let used = number(value["usedPercent"]),
            let duration = number(value["windowDurationMins"])
        else {
            throw QuotaError.invalidResponse("Missing numeric fields in \(name) window")
        }
        return QuotaWindow(
            usedPercent: used,
            windowDurationMins: Int(duration),
            resetsAt: number(value["resetsAt"])
        )
    }

    private static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber { return number.doubleValue }
        if let string = value as? String { return Double(string) }
        return nil
    }
}

enum QuotaError: LocalizedError {
    case codexBinaryNotFound
    case launchFailed(String)
    case timeout
    case invalidResponse(String)
    case unstableSnapshot

    var errorDescription: String? {
        switch self {
        case .codexBinaryNotFound:
            "Could not find the Codex executable. Set CODEX_BINARY to its absolute path."
        case .launchFailed(let message):
            "Could not launch Codex app-server: \(message)"
        case .timeout:
            "Timed out waiting for Codex app-server."
        case .invalidResponse(let message):
            "Invalid Codex rate-limit response: \(message)"
        case .unstableSnapshot:
            "Codex returned inconsistent rate-limit snapshots; keeping the last confirmed values."
        }
    }
}
