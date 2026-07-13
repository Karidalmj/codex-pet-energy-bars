import AppKit
import Foundation

struct EnergyColorConfiguration: Equatable {
    static let defaultColors = EnergyColorConfiguration(
        weeklyHex: "#8C5CF5",
        todayHex: "#F57D14"
    )!

    let weeklyHex: String
    let todayHex: String

    private struct StoredColors: Codable {
        let schemaVersion: Int
        let weeklyColor: String
        let todayColor: String
    }

    private struct LegacyStoredColors: Codable {
        let schemaVersion: Int
        let weeklyColor: String
        let fiveHourColor: String
    }

    init?(weeklyHex: String, todayHex: String) {
        guard let weekly = Self.normalizedHex(weeklyHex),
              let today = Self.normalizedHex(todayHex) else { return nil }
        self.weeklyHex = weekly
        self.todayHex = today
    }

    var weeklyColor: NSColor {
        Self.color(from: weeklyHex)
    }

    var todayColor: NSColor {
        Self.color(from: todayHex)
    }

    static func load(environment: [String: String] = ProcessInfo.processInfo.environment) -> EnergyColorConfiguration {
        let url = configurationURL(environment: environment)
        guard let data = try? Data(contentsOf: url) else { return defaultColors }
        if let stored = try? JSONDecoder().decode(StoredColors.self, from: data),
           let colors = EnergyColorConfiguration(
               weeklyHex: stored.weeklyColor,
               todayHex: stored.todayColor
           ) {
            return colors
        }
        if let legacy = try? JSONDecoder().decode(LegacyStoredColors.self, from: data),
           let colors = EnergyColorConfiguration(
               weeklyHex: legacy.weeklyColor,
               todayHex: legacy.fiveHourColor
           ) {
            return colors
        }
        return defaultColors
    }

    func save(environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        let url = Self.configurationURL(environment: environment)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try encodedData().write(to: url, options: .atomic)
    }

    func encodedData() throws -> Data {
        let stored = StoredColors(
            schemaVersion: 2,
            weeklyColor: weeklyHex,
            todayColor: todayHex
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(stored) + Data("\n".utf8)
    }

    static func configurationURL(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let override = environment["CODEX_PET_COLOR_CONFIG"], !override.isEmpty {
            return URL(fileURLWithPath: override)
        }
        let home = environment["HOME"].map { URL(fileURLWithPath: $0, isDirectory: true) }
            ?? FileManager.default.homeDirectoryForCurrentUser
        return home.appendingPathComponent(
            ".local/share/codex-pet-energy-bars/config/colors.json"
        )
    }

    static func normalizedHex(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let digits = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        let allowed = CharacterSet(charactersIn: "0123456789abcdefABCDEF")
        guard digits.count == 6,
              digits.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return "#\(digits.uppercased())"
    }

    private static func color(from hex: String) -> NSColor {
        var value: UInt64 = 0
        Scanner(string: String(hex.dropFirst())).scanHexInt64(&value)
        return NSColor(
            srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1
        )
    }
}
