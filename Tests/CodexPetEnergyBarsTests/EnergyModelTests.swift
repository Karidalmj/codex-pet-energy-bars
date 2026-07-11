import XCTest
@testable import CodexPetEnergyBars

final class EnergyModelTests: XCTestCase {
    func testFiveEnergyBands() {
        XCTAssertEqual(EnergyLevel(remainingPercent: 100), .energized)
        XCTAssertEqual(EnergyLevel(remainingPercent: 80), .energized)
        XCTAssertEqual(EnergyLevel(remainingPercent: 79.9), .steady)
        XCTAssertEqual(EnergyLevel(remainingPercent: 60), .steady)
        XCTAssertEqual(EnergyLevel(remainingPercent: 40), .tired)
        XCTAssertEqual(EnergyLevel(remainingPercent: 20), .drained)
        XCTAssertEqual(EnergyLevel(remainingPercent: 19.9), .exhausted)
        XCTAssertEqual(EnergyLevel(remainingPercent: 0), .exhausted)
    }

    func testColorConfigurationNormalizesAndAppliesBothColors() throws {
        let colors = try XCTUnwrap(
            EnergyColorConfiguration(weeklyHex: "12abEF", fiveHourHex: "#f57d14")
        )
        XCTAssertEqual(colors.weeklyHex, "#12ABEF")
        XCTAssertEqual(colors.fiveHourHex, "#F57D14")
        XCTAssertNil(EnergyColorConfiguration(weeklyHex: "purple", fiveHourHex: "#F57D14"))

        let weekly = try XCTUnwrap(colors.weeklyColor.usingColorSpace(.sRGB))
        XCTAssertEqual(weekly.redComponent, 0x12 / 255.0, accuracy: 0.0001)
        XCTAssertEqual(weekly.greenComponent, 0xAB / 255.0, accuracy: 0.0001)
        XCTAssertEqual(weekly.blueComponent, 0xEF / 255.0, accuracy: 0.0001)
    }

    func testColorConfigurationRoundTripsFromDisk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let configURL = root.appendingPathComponent("colors.json")
        let environment = ["CODEX_PET_COLOR_CONFIG": configURL.path]
        let expected = try XCTUnwrap(
            EnergyColorConfiguration(weeklyHex: "#4C9AFF", fiveHourHex: "#35C759")
        )

        try expected.save(environment: environment)

        XCTAssertEqual(EnergyColorConfiguration.load(environment: environment), expected)
    }

    func testParserMapsShortAndLongWindows() throws {
        let response: [String: Any] = [
            "result": ["rateLimits": [
                "primary": ["usedPercent": 11, "windowDurationMins": 300, "resetsAt": 1234],
                "secondary": ["usedPercent": 61, "windowDurationMins": 10080, "resetsAt": 5678]
            ]]
        ]
        let snapshot = try QuotaParser.snapshot(from: response, now: Date(timeIntervalSince1970: 10))
        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 89)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 39)
        XCTAssertEqual(snapshot.energyLevel, .energized)
    }

    func testParserRejectsAnotherModelEvenWhenKeyedCodexBucketExists() {
        let response: [String: Any] = [
            "result": [
                // This compatibility field can point at a separately metered
                // model and report 100% remaining even when Codex Settings does not.
                "rateLimits": [
                    "limitId": "codex_bengalfox",
                    "primary": ["usedPercent": 0, "windowDurationMins": 300],
                    "secondary": ["usedPercent": 0, "windowDurationMins": 10080]
                ],
                "rateLimitsByLimitId": [
                    "codex": [
                        "limitId": "codex",
                        "primary": ["usedPercent": 5, "windowDurationMins": 300],
                        "secondary": ["usedPercent": 3, "windowDurationMins": 10080]
                    ],
                    "codex_bengalfox": [
                        "limitId": "codex_bengalfox",
                        "primary": ["usedPercent": 0, "windowDurationMins": 300],
                        "secondary": ["usedPercent": 0, "windowDurationMins": 10080]
                    ]
                ]
            ]
        ]

        XCTAssertThrowsError(try QuotaParser.snapshot(from: response))
    }

    func testParserPrefersSettingsRootWhenMultiBucketMapBrieflyDisagrees() throws {
        let response: [String: Any] = [
            "result": [
                "rateLimits": [
                    "limitId": "codex",
                    "primary": ["usedPercent": 5, "windowDurationMins": 300],
                    "secondary": ["usedPercent": 3, "windowDurationMins": 10080]
                ],
                "rateLimitsByLimitId": [
                    "codex": [
                        "limitId": "codex",
                        "primary": ["usedPercent": 1, "windowDurationMins": 300],
                        "secondary": ["usedPercent": 0, "windowDurationMins": 10080]
                    ]
                ]
            ]
        ]

        let snapshot = try QuotaParser.snapshot(from: response)
        XCTAssertEqual(snapshot.fiveHour.remainingPercent, 95)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 97)
    }

    func testOverlayGeometryKeepsPetAligned() {
        let anchor = PetAnchor(
            x: 1236, y: 492, width: 113, height: 123,
            displayX: 0, displayY: 0, displayWidth: 1470, displayHeight: 956
        )
        let frame = OverlayGeometry.panelFrame(for: anchor)
        XCTAssertEqual(frame.origin.x, 1232)
        XCTAssertEqual(frame.origin.y, 341)
        XCTAssertEqual(frame.width, 121)
        XCTAssertEqual(frame.height, 151)
    }

    func testOverlayGeometryFollowsEveryPetMovementDelta() {
        let first = PetAnchor(
            x: 100, y: 200, width: 113, height: 123,
            displayX: 0, displayY: 0, displayWidth: 1470, displayHeight: 956
        )
        let moved = PetAnchor(
            x: 117, y: 211, width: 113, height: 123,
            displayX: 0, displayY: 0, displayWidth: 1470, displayHeight: 956
        )
        let firstFrame = OverlayGeometry.panelFrame(for: first)
        let movedFrame = OverlayGeometry.panelFrame(for: moved)

        XCTAssertEqual(movedFrame.origin.x - firstFrame.origin.x, 17)
        XCTAssertEqual(movedFrame.origin.y - firstFrame.origin.y, -11)
        XCTAssertEqual(OverlayController.petTrackingFramesPerSecond, 60)
    }

    func testQuotaSnapshotExpiresInsteadOfPresentingStaleValuesAsCurrent() {
        let snapshot = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 5, windowDurationMins: 300, resetsAt: nil),
            weekly: QuotaWindow(usedPercent: 3, windowDurationMins: 10080, resetsAt: nil),
            fetchedAt: Date(timeIntervalSince1970: 100)
        )
        XCTAssertTrue(snapshot.isFresh(at: Date(timeIntervalSince1970: 219), maxAge: 120))
        XCTAssertFalse(snapshot.isFresh(at: Date(timeIntervalSince1970: 220), maxAge: 120))
    }

    func testSnapshotContinuityRejectsTheIntermittentResetWindow() {
        let accepted = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 58, windowDurationMins: 300, resetsAt: 1_783_742_600),
            weekly: QuotaWindow(usedPercent: 9, windowDurationMins: 10080, resetsAt: 1_784_329_400),
            fetchedAt: Date()
        )
        let next = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 59, windowDurationMins: 300, resetsAt: 1_783_742_600),
            weekly: QuotaWindow(usedPercent: 9, windowDurationMins: 10080, resetsAt: 1_784_329_400),
            fetchedAt: Date()
        )
        let intermittent = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 2, windowDurationMins: 300, resetsAt: 1_783_747_886),
            weekly: QuotaWindow(usedPercent: 0, windowDurationMins: 10080, resetsAt: 1_784_334_686),
            fetchedAt: Date()
        )
        let regressedSameWindow = QuotaSnapshot(
            fiveHour: QuotaWindow(usedPercent: 57, windowDurationMins: 300, resetsAt: 1_783_742_600),
            weekly: QuotaWindow(usedPercent: 8, windowDurationMins: 10080, resetsAt: 1_784_329_400),
            fetchedAt: Date()
        )

        XCTAssertTrue(next.representsSameWindows(as: accepted))
        XCTAssertTrue(next.doesNotRegress(from: accepted))
        XCTAssertFalse(intermittent.representsSameWindows(as: accepted))
        XCTAssertFalse(intermittent.doesNotRegress(from: accepted))
        XCTAssertTrue(regressedSameWindow.representsSameWindows(as: accepted))
        XCTAssertFalse(regressedSameWindow.doesNotRegress(from: accepted))
    }

    func testParserRejectsKnownModelBucketWhenMainCodexBucketIsMissing() {
        let response: [String: Any] = [
            "result": [
                "rateLimits": [
                    "limitId": "codex_bengalfox",
                    "primary": ["usedPercent": 0, "windowDurationMins": 300],
                    "secondary": ["usedPercent": 0, "windowDurationMins": 10080]
                ]
            ]
        ]
        XCTAssertThrowsError(try QuotaParser.snapshot(from: response))
    }

    func testEnergyPackChangesAssetWithoutChangingSelectedPet() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent("config.toml")
        let packDir = root.appendingPathComponent("packs/sample-pet", isDirectory: true)
        let sourceDir = packDir.appendingPathComponent("levels/2", isDirectory: true)
        let petDir = root.appendingPathComponent("pets/sample-pet", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: petDir, withIntermediateDirectories: true)
        try "selected-avatar-id = \"custom:sample-pet\"\n".write(to: config, atomically: true, encoding: .utf8)
        try """
        {"schemaVersion":2,"petID":"sample-pet","levels":{"2":"levels/2/spritesheet.webp"},"legacyPetIDs":{"2":"sample-pet-energy-2"}}
        """.write(to: packDir.appendingPathComponent("pack.json"), atomically: true, encoding: .utf8)
        try Data("drained-state".utf8).write(to: sourceDir.appendingPathComponent("spritesheet.webp"))
        try Data("original-state".utf8).write(to: petDir.appendingPathComponent("spritesheet.webp"))

        var reloads = 0
        let manager = EnergyPackManager(
            configURL: config,
            packsRoot: root.appendingPathComponent("packs"),
            petsRoot: root.appendingPathComponent("pets"),
            stateRoot: root.appendingPathComponent("state"),
            reloadAvatar: { reloads += 1 }
        )
        manager.apply(level: .drained)

        XCTAssertTrue(try String(contentsOf: config).contains("custom:sample-pet\""))
        XCTAssertEqual(try Data(contentsOf: petDir.appendingPathComponent("spritesheet.webp")), Data("drained-state".utf8))
        XCTAssertEqual(reloads, 1)

        manager.apply(level: .drained)
        XCTAssertEqual(reloads, 1, "The same level must not rewrite or reload the pet every refresh")
    }

    func testEnergyPackMigratesLegacySelectionIntoSinglePet() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent("config.toml")
        let packDir = root.appendingPathComponent("packs/sample-pet", isDirectory: true)
        let sourceDir = packDir.appendingPathComponent("levels/4", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try "selected-avatar-id = \"custom:sample-pet-energy-4\"\n".write(to: config, atomically: true, encoding: .utf8)
        try """
        {"schemaVersion":2,"petID":"sample-pet","levels":{"4":"levels/4/spritesheet.webp"},"legacyPetIDs":{"4":"sample-pet-energy-4"}}
        """.write(to: packDir.appendingPathComponent("pack.json"), atomically: true, encoding: .utf8)
        try Data("steady-state".utf8).write(to: sourceDir.appendingPathComponent("spritesheet.webp"))

        var reloads = 0
        let manager = EnergyPackManager(
            configURL: config,
            packsRoot: root.appendingPathComponent("packs"),
            petsRoot: root.appendingPathComponent("pets"),
            stateRoot: root.appendingPathComponent("state"),
            reloadAvatar: { reloads += 1 }
        )
        try manager.migrateLegacySelection()

        XCTAssertTrue(try String(contentsOf: config).contains("custom:sample-pet\""))
        XCTAssertEqual(
            try Data(contentsOf: root.appendingPathComponent("pets/sample-pet/spritesheet.webp")),
            Data("steady-state".utf8)
        )
        XCTAssertEqual(reloads, 1)
    }

    func testSchemaOnePackRemainsReadableDuringUpgrade() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent("config.toml")
        let packDir = root.appendingPathComponent("packs/sample-pet", isDirectory: true)
        try FileManager.default.createDirectory(at: packDir, withIntermediateDirectories: true)
        try "selected-avatar-id = \"custom:sample-pet\"\n".write(to: config, atomically: true, encoding: .utf8)
        try """
        {"basePetID":"sample-pet","levels":{"2":"sample-pet-energy-2"}}
        """.write(to: packDir.appendingPathComponent("pack.json"), atomically: true, encoding: .utf8)

        let manager = EnergyPackManager(configURL: config, packsRoot: root.appendingPathComponent("packs"))
        manager.apply(level: .drained)
        XCTAssertTrue(try String(contentsOf: config).contains("custom:sample-pet-energy-2"))
        try manager.restoreBasePet()
        XCTAssertTrue(try String(contentsOf: config).contains("custom:sample-pet\""))
    }

    func testFindsDedicatedAvatarRendererProcess() {
        let processes = """
          100 /Applications/ChatGPT.app/Helpers/Codex (Renderer) --renderer-client-id=5
          101 /Applications/ChatGPT.app/Helpers/Codex (Renderer) --renderer-client-id=6
          102 /Applications/ChatGPT.app/Helpers/Codex (Renderer) --renderer-client-id=7
        """
        XCTAssertEqual(AvatarRendererReloader.avatarRendererPID(from: processes), 101)
    }
}
