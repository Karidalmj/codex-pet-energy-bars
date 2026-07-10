import Foundation

struct EnergyPackManifest: Codable {
    let basePetID: String
    let levels: [String: String]

    var allPetIDs: Set<String> {
        Set([basePetID] + levels.values)
    }
}

final class EnergyPackManager {
    private let configURL: URL
    private let packsRoot: URL
    private let reloadAvatar: () -> Void

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexHome = URL(fileURLWithPath: environment["CODEX_HOME"] ?? home.appendingPathComponent(".codex").path)
        configURL = codexHome.appendingPathComponent("config.toml")
        packsRoot = home.appendingPathComponent(".local/share/codex-pet-energy-bars/energy-packs")
        reloadAvatar = AvatarRendererReloader.reload
    }

    init(configURL: URL, packsRoot: URL, reloadAvatar: @escaping () -> Void = {}) {
        self.configURL = configURL
        self.packsRoot = packsRoot
        self.reloadAvatar = reloadAvatar
    }

    func apply(level: EnergyLevel) {
        do {
            let selectedID = try readSelectedPetID()
            guard let pack = try findPack(containing: selectedID),
                  let targetID = pack.levels[String(level.rawValue)] else { return }
            if selectedID != targetID {
                try setSelectedPetID(targetID)
                reloadAvatar()
            }
        } catch {
            fputs("codex-pet-energy-bars: could not switch pet energy animation: \(error.localizedDescription)\n", stderr)
        }
    }

    func restoreBasePet() throws {
        let selectedID = try readSelectedPetID()
        guard let pack = try findPack(containing: selectedID), selectedID != pack.basePetID else { return }
        try setSelectedPetID(pack.basePetID)
        reloadAvatar()
    }

    private func manifests() throws -> [EnergyPackManifest] {
        guard FileManager.default.fileExists(atPath: packsRoot.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(
            at: packsRoot,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).compactMap { directory in
            let url = directory.appendingPathComponent("pack.json")
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(EnergyPackManifest.self, from: data)
        }
    }

    private func findPack(containing petID: String) throws -> EnergyPackManifest? {
        try manifests().first { $0.allPetIDs.contains(petID) }
    }

    private func readSelectedPetID() throws -> String {
        let config = try String(contentsOf: configURL, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"selected-avatar-id\s*=\s*\"custom:([^\"]+)\""#)
        let range = NSRange(config.startIndex..<config.endIndex, in: config)
        guard let match = regex.firstMatch(in: config, range: range),
              let idRange = Range(match.range(at: 1), in: config) else {
            throw QuotaError.invalidResponse("No custom selected-avatar-id in Codex config")
        }
        return String(config[idRange])
    }

    private func setSelectedPetID(_ petID: String) throws {
        let config = try String(contentsOf: configURL, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"selected-avatar-id\s*=\s*\"custom:[^\"]+\""#)
        let range = NSRange(config.startIndex..<config.endIndex, in: config)
        guard regex.firstMatch(in: config, range: range) != nil else {
            throw QuotaError.invalidResponse("No custom selected-avatar-id in Codex config")
        }
        let updated = regex.stringByReplacingMatches(
            in: config,
            range: range,
            withTemplate: "selected-avatar-id = \"custom:\(petID)\""
        )
        try updated.write(to: configURL, atomically: true, encoding: .utf8)
    }
}
