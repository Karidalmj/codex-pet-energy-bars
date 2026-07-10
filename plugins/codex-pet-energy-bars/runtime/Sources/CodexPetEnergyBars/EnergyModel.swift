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

    func isNotOlder(than previous: QuotaSnapshot) -> Bool {
        Self.isNotOlder(fiveHour.resetsAt, than: previous.fiveHour.resetsAt)
            && Self.isNotOlder(weekly.resetsAt, than: previous.weekly.resetsAt)
    }

    private static func isNotOlder(_ candidate: TimeInterval?, than previous: TimeInterval?) -> Bool {
        guard let candidate, let previous else { return true }
        // The service can report the same reset boundary with a few seconds of
        // jitter. Only reject a response when it is clearly from an older window.
        return candidate + 60 >= previous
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

    var moodGlyph: String? {
        switch self {
        case .energized: "⚡"
        case .steady: "•"
        case .tired: "z"
        case .drained: "zz"
        case .exhausted: "zzz"
        }
    }

}

enum QuotaParser {
    static func snapshot(from response: [String: Any], now: Date = Date()) throws -> QuotaSnapshot {
        guard
            let result = response["result"] as? [String: Any],
            let limits = result["rateLimits"] as? [String: Any],
            let primary = limits["primary"] as? [String: Any],
            let secondary = limits["secondary"] as? [String: Any]
        else {
            throw QuotaError.invalidResponse("Missing result.rateLimits.primary or secondary")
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
        }
    }
}
