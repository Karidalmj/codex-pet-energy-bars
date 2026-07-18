import Foundation

/// Persists Codex's built-in non-native pet rendering preference. Current
/// native rendering adds a fog layer behind the mascot; the legacy renderer
/// keeps the pet transparent and still exposes the geometry this companion
/// needs. Codex reads this atom when the desktop app next starts.
final class CodexAppearancePreference {
    static let atomKey = "avatar-overlay-force-non-native-rendering"
    static let persistedAtomsKey = "electron-persisted-atom-state"

    let stateURL: URL
    let backupURL: URL

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        let codexHome = environment["CODEX_HOME"] ?? NSString(string: "~/.codex").expandingTildeInPath
        let dataHome = environment["CODEX_PET_DATA_HOME"]
            ?? NSString(string: "~/.local/share/codex-pet-energy-bars").expandingTildeInPath
        stateURL = URL(fileURLWithPath: codexHome)
            .appendingPathComponent(".codex-global-state.json")
        backupURL = URL(fileURLWithPath: dataHome)
            .appendingPathComponent("state/native-rendering-preference.json")
    }

    init(stateURL: URL, backupURL: URL) {
        self.stateURL = stateURL
        self.backupURL = backupURL
    }

    /// Returns true when the preference is present. A short stability window
    /// avoids racing Codex while it atomically replaces its global-state file.
    @discardableResult
    func ensureShadowlessPet(
        minimumFileAge: TimeInterval = 0.75,
        now: Date = Date()
    ) throws -> Bool {
        let attributesBefore = try FileManager.default.attributesOfItem(atPath: stateURL.path)
        let modificationDate = attributesBefore[.modificationDate] as? Date ?? .distantPast
        guard now.timeIntervalSince(modificationDate) >= minimumFileAge else { return false }

        var root = try readRoot()
        var atoms = root[Self.persistedAtomsKey] as? [String: Any] ?? [:]
        if atoms[Self.atomKey] as? Bool == true { return true }

        try preserveOriginalValueIfNeeded(atoms[Self.atomKey])
        atoms[Self.atomKey] = true
        root[Self.persistedAtomsKey] = atoms

        let attributesAfter = try FileManager.default.attributesOfItem(atPath: stateURL.path)
        let latestModificationDate = attributesAfter[.modificationDate] as? Date ?? .distantPast
        guard latestModificationDate == modificationDate else { return false }

        try writeRoot(root)
        return true
    }

    func restoreOriginalPreference() throws {
        guard FileManager.default.fileExists(atPath: backupURL.path) else { return }
        let data = try Data(contentsOf: backupURL)
        guard let marker = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw QuotaError.invalidResponse("Pet appearance backup is not a JSON object")
        }
        var root = try readRoot()
        var atoms = root[Self.persistedAtomsKey] as? [String: Any] ?? [:]
        if marker["hadValue"] as? Bool == true, let value = marker["value"] {
            atoms[Self.atomKey] = value
        } else {
            atoms.removeValue(forKey: Self.atomKey)
        }
        root[Self.persistedAtomsKey] = atoms
        try writeRoot(root)
        try FileManager.default.removeItem(at: backupURL)
    }

    private func preserveOriginalValueIfNeeded(_ value: Any?) throws {
        guard !FileManager.default.fileExists(atPath: backupURL.path) else { return }
        try FileManager.default.createDirectory(
            at: backupURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        var marker: [String: Any] = ["hadValue": value != nil]
        if let value {
            marker["value"] = value
        }
        let data = try JSONSerialization.data(withJSONObject: marker, options: [.sortedKeys])
        try data.write(to: backupURL, options: .atomic)
    }

    private func readRoot() throws -> [String: Any] {
        let data = try Data(contentsOf: stateURL)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw QuotaError.invalidResponse("Codex global state is not a JSON object")
        }
        return root
    }

    private func writeRoot(_ root: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
        try data.write(to: stateURL, options: .atomic)
    }
}
