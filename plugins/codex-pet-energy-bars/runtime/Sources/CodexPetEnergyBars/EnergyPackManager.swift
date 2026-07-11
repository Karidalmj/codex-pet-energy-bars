import Foundation

struct EnergyPackManifest: Decodable {
    let schemaVersion: Int
    let petID: String
    let petManifest: String
    let spritesheetPath: String
    let defaultLevel: Int
    let levels: [String: String]
    let legacyPetIDs: [String: String]

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case petID
        case basePetID
        case petManifest
        case spritesheetPath
        case defaultLevel
        case levels
        case legacyPetIDs
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        levels = try container.decode([String: String].self, forKey: .levels)

        let stableID = try container.decodeIfPresent(String.self, forKey: .petID)
            ?? container.decodeIfPresent(String.self, forKey: .basePetID)
        guard let stableID, !stableID.isEmpty else {
            throw DecodingError.keyNotFound(
                CodingKeys.petID,
                DecodingError.Context(
                    codingPath: container.codingPath,
                    debugDescription: "Energy pack needs petID or basePetID"
                )
            )
        }
        petID = stableID
        petManifest = try container.decodeIfPresent(String.self, forKey: .petManifest) ?? "pet.json"
        spritesheetPath = try container.decodeIfPresent(String.self, forKey: .spritesheetPath) ?? "spritesheet.webp"
        defaultLevel = try container.decodeIfPresent(Int.self, forKey: .defaultLevel) ?? 5

        if schemaVersion >= 2 {
            legacyPetIDs = try container.decodeIfPresent([String: String].self, forKey: .legacyPetIDs) ?? [:]
        } else {
            // Schema 1 stored five separate pet IDs in `levels`.
            legacyPetIDs = levels
        }
    }

    var usesSinglePetAssets: Bool {
        schemaVersion >= 2
    }

    var allSelectablePetIDs: Set<String> {
        Set([petID] + Array(legacyPetIDs.values))
    }
}

private struct LocatedEnergyPack {
    let manifest: EnergyPackManifest
    let directory: URL
}

final class EnergyPackManager {
    private let configURL: URL
    private let packsRoot: URL
    private let petsRoot: URL
    private let stateRoot: URL
    private let reloadAvatar: () -> Void

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let codexHome = URL(fileURLWithPath: environment["CODEX_HOME"] ?? home.appendingPathComponent(".codex").path)
        let dataRoot = home.appendingPathComponent(".local/share/codex-pet-energy-bars")
        configURL = codexHome.appendingPathComponent("config.toml")
        packsRoot = dataRoot.appendingPathComponent("energy-packs")
        petsRoot = codexHome.appendingPathComponent("pets")
        stateRoot = dataRoot.appendingPathComponent("state/active-levels")
        reloadAvatar = AvatarRendererReloader.reload
    }

    init(
        configURL: URL,
        packsRoot: URL,
        petsRoot: URL? = nil,
        stateRoot: URL? = nil,
        reloadAvatar: @escaping () -> Void = {}
    ) {
        self.configURL = configURL
        self.packsRoot = packsRoot
        self.petsRoot = petsRoot ?? configURL.deletingLastPathComponent().appendingPathComponent("pets")
        self.stateRoot = stateRoot ?? packsRoot.deletingLastPathComponent().appendingPathComponent("state/active-levels")
        self.reloadAvatar = reloadAvatar
    }

    func apply(level: EnergyLevel) {
        do {
            let selectedID = try readSelectedPetID()
            guard let pack = try findPack(containing: selectedID) else { return }

            if pack.manifest.usesSinglePetAssets {
                try applySinglePet(pack: pack, selectedID: selectedID, level: level)
            } else {
                try applyLegacyVariant(pack: pack, selectedID: selectedID, level: level)
            }
        } catch {
            fputs("codex-pet-energy-bars: could not switch pet energy animation: \(error.localizedDescription)\n", stderr)
        }
    }

    func migrateLegacySelection() throws {
        guard let selectedID = try readSelectedPetIDIfPresent(),
              let pack = try findPack(containing: selectedID),
              pack.manifest.usesSinglePetAssets,
              selectedID != pack.manifest.petID else { return }

        if let entry = pack.manifest.legacyPetIDs.first(where: { $0.value == selectedID }),
           let rawValue = Int(entry.key) {
            let level = EnergyLevel(legacyRawValue: rawValue)
            try applySinglePet(pack: pack, selectedID: selectedID, level: level)
        } else {
            try setSelectedPetID(pack.manifest.petID)
            reloadAvatar()
        }
    }

    func restoreBasePet() throws {
        guard let selectedID = try readSelectedPetIDIfPresent(),
              let pack = try findPack(containing: selectedID),
              selectedID != pack.manifest.petID else { return }
        try setSelectedPetID(pack.manifest.petID)
        reloadAvatar()
    }

    private func applySinglePet(pack: LocatedEnergyPack, selectedID: String, level: EnergyLevel) throws {
        let levelKey = assetLevelKey(for: level, in: pack.manifest)
        guard let relativeAssetPath = pack.manifest.levels[levelKey] else {
            throw QuotaError.invalidResponse("Energy pack has no level \(levelKey) asset")
        }

        let sourceURL = try resolvedPackFile(relativeAssetPath, in: pack.directory)
        let petDirectory = petsRoot.appendingPathComponent(pack.manifest.petID, isDirectory: true)
        let destinationURL = petDirectory.appendingPathComponent(pack.manifest.spritesheetPath)
        let stateURL = activeLevelURL(for: pack.manifest.petID)
        let activeLevel = try? String(contentsOf: stateURL, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        var needsReload = false
        guard FileManager.default.fileExists(atPath: sourceURL.path) else {
            throw QuotaError.invalidResponse("Missing energy asset at \(sourceURL.path)")
        }
        let sourceData = try Data(contentsOf: sourceURL, options: .mappedIfSafe)
        let installedData = try? Data(contentsOf: destinationURL, options: .mappedIfSafe)
        if activeLevel != levelKey || installedData != sourceData {
            try FileManager.default.createDirectory(at: petDirectory, withIntermediateDirectories: true)
            try sourceData.write(to: destinationURL, options: .atomic)
            try FileManager.default.createDirectory(at: stateRoot, withIntermediateDirectories: true)
            try levelKey.write(to: stateURL, atomically: true, encoding: .utf8)
            needsReload = true
        }

        if selectedID != pack.manifest.petID {
            try setSelectedPetID(pack.manifest.petID)
            needsReload = true
        }

        if needsReload {
            reloadAvatar()
        }
    }

    private func applyLegacyVariant(pack: LocatedEnergyPack, selectedID: String, level: EnergyLevel) throws {
        let levelKey = assetLevelKey(for: level, in: pack.manifest)
        guard let targetID = pack.manifest.levels[levelKey] else { return }
        if selectedID != targetID {
            try setSelectedPetID(targetID)
            reloadAvatar()
        }
    }

    private func assetLevelKey(for level: EnergyLevel, in manifest: EnergyPackManifest) -> String {
        // Older private packs used five levels. Keep them usable while the
        // public runtime moves to three clearly distinguishable states.
        if manifest.levels["5"] != nil {
            switch level {
            case .lively: return "5"
            case .drowsy: return "3"
            case .sleepy: return "1"
            }
        }
        return String(level.rawValue)
    }

    private func manifests() throws -> [LocatedEnergyPack] {
        guard FileManager.default.fileExists(atPath: packsRoot.path) else { return [] }
        return try FileManager.default.contentsOfDirectory(
            at: packsRoot,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ).compactMap { directory in
            let url = directory.appendingPathComponent("pack.json")
            guard let data = try? Data(contentsOf: url),
                  let manifest = try? JSONDecoder().decode(EnergyPackManifest.self, from: data) else { return nil }
            return LocatedEnergyPack(manifest: manifest, directory: directory)
        }
    }

    private func findPack(containing petID: String) throws -> LocatedEnergyPack? {
        try manifests().first { $0.manifest.allSelectablePetIDs.contains(petID) }
    }

    private func resolvedPackFile(_ relativePath: String, in directory: URL) throws -> URL {
        guard !relativePath.isEmpty, !relativePath.hasPrefix("/") else {
            throw QuotaError.invalidResponse("Energy asset path must be relative")
        }
        let root = directory.standardizedFileURL
        let candidate = root.appendingPathComponent(relativePath).standardizedFileURL
        guard candidate.path.hasPrefix(root.path + "/") else {
            throw QuotaError.invalidResponse("Energy asset path escapes its pack")
        }
        return candidate
    }

    private func activeLevelURL(for petID: String) -> URL {
        let safeID = petID.replacingOccurrences(of: "/", with: "_")
        return stateRoot.appendingPathComponent("\(safeID).level")
    }

    private func readSelectedPetIDIfPresent() throws -> String? {
        let config = try String(contentsOf: configURL, encoding: .utf8)
        let regex = try NSRegularExpression(pattern: #"selected-avatar-id\s*=\s*\"custom:([^\"]+)\""#)
        let range = NSRange(config.startIndex..<config.endIndex, in: config)
        guard let match = regex.firstMatch(in: config, range: range),
              let idRange = Range(match.range(at: 1), in: config) else { return nil }
        return String(config[idRange])
    }

    private func readSelectedPetID() throws -> String {
        guard let selectedID = try readSelectedPetIDIfPresent() else {
            throw QuotaError.invalidResponse("No custom selected-avatar-id in Codex config")
        }
        return selectedID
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
