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
    let weekly: QuotaWindow
    let fetchedAt: Date

    var energyLevel: EnergyLevel {
        EnergyLevel(remainingPercent: weekly.remainingPercent)
    }

    func isFresh(at now: Date = Date(), maxAge: TimeInterval) -> Bool {
        now.timeIntervalSince(fetchedAt) < maxAge
    }

    func representsSameWindows(as other: QuotaSnapshot) -> Bool {
        weekly.resetsAt == other.weekly.resetsAt
    }

    func doesNotRegress(from other: QuotaSnapshot) -> Bool {
        weekly.usedPercent >= other.weekly.usedPercent
    }
}

enum EnergyLevel: Int, CaseIterable, Codable {
    case sleepy = 1
    case drowsy = 2
    case lively = 3

    init(remainingPercent: Double) {
        switch remainingPercent {
        case 70...: self = .lively
        case 30..<70: self = .drowsy
        default: self = .sleepy
        }
    }

    init(legacyRawValue: Int) {
        switch legacyRawValue {
        case 4...: self = .lively
        case 2...3: self = .drowsy
        default: self = .sleepy
        }
    }

    var name: String {
        switch self {
        case .lively: "Lively"
        case .drowsy: "Drowsy"
        case .sleepy: "Sleepy"
        }
    }

}

enum QuotaParser {
    static func snapshot(from response: [String: Any], now: Date = Date()) throws -> QuotaSnapshot {
        guard
            let result = response["result"] as? [String: Any],
            let limits = codexLimits(from: result),
            let primary = limits["primary"] as? [String: Any]
        else {
            throw QuotaError.invalidResponse("Missing Codex weekly rate-limit window")
        }

        var windows = [try parseWindow(primary, name: "primary")]
        if let secondary = limits["secondary"] as? [String: Any] {
            windows.append(try parseWindow(secondary, name: "secondary"))
        }
        guard let weekly = windows.max(by: {
            $0.windowDurationMins < $1.windowDurationMins
        }), weekly.windowDurationMins >= 10_080 else {
            throw QuotaError.invalidResponse("Codex response has no weekly rate-limit window")
        }

        return QuotaSnapshot(weekly: weekly, fetchedAt: now)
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

    /// A long-lived Codex app-server can retain an OAuth token after Codex has
    /// refreshed or replaced it. Server and protocol failures therefore need
    /// a fresh child process; snapshot instability is a data-quality issue and
    /// should keep using the same session while preserving the last good value.
    var requiresSessionRestart: Bool {
        switch self {
        case .unstableSnapshot, .codexBinaryNotFound:
            false
        case .launchFailed, .timeout, .invalidResponse:
            true
        }
    }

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
