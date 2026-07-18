import XCTest
@testable import CodexPetEnergyBars

final class EnergyModelTests: XCTestCase {
    func testThreeEnergyBands() {
        XCTAssertEqual(EnergyLevel(remainingPercent: 100), .lively)
        XCTAssertEqual(EnergyLevel(remainingPercent: 70), .lively)
        XCTAssertEqual(EnergyLevel(remainingPercent: 69.9), .drowsy)
        XCTAssertEqual(EnergyLevel(remainingPercent: 30), .drowsy)
        XCTAssertEqual(EnergyLevel(remainingPercent: 29.9), .sleepy)
        XCTAssertEqual(EnergyLevel(remainingPercent: 0), .sleepy)
        XCTAssertEqual(EnergyLevel(legacyRawValue: 5), .lively)
        XCTAssertEqual(EnergyLevel(legacyRawValue: 3), .drowsy)
        XCTAssertEqual(EnergyLevel(legacyRawValue: 1), .sleepy)
    }

    func testColorConfigurationNormalizesAndAppliesBothColors() throws {
        let colors = try XCTUnwrap(
            EnergyColorConfiguration(weeklyHex: "12abEF", todayHex: "#f57d14")
        )
        XCTAssertEqual(colors.weeklyHex, "#12ABEF")
        XCTAssertEqual(colors.todayHex, "#F57D14")
        XCTAssertNil(EnergyColorConfiguration(weeklyHex: "purple", todayHex: "#F57D14"))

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
            EnergyColorConfiguration(weeklyHex: "#4C9AFF", todayHex: "#35C759")
        )

        try expected.save(environment: environment)

        XCTAssertEqual(EnergyColorConfiguration.load(environment: environment), expected)
    }

    func testColorConfigurationMigratesLegacyFiveHourColorToToday() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let configURL = root.appendingPathComponent("colors.json")
        try "{\"schemaVersion\":1,\"weeklyColor\":\"#8C5CF5\",\"fiveHourColor\":\"#F57D14\"}"
            .write(to: configURL, atomically: true, encoding: .utf8)

        let colors = EnergyColorConfiguration.load(
            environment: ["CODEX_PET_COLOR_CONFIG": configURL.path]
        )
        XCTAssertEqual(colors.weeklyHex, "#8C5CF5")
        XCTAssertEqual(colors.todayHex, "#F57D14")
    }

    func testParserAcceptsCurrentWeeklyOnlyWindow() throws {
        let response: [String: Any] = [
            "result": ["rateLimits": [
                "limitId": "codex",
                "primary": ["usedPercent": 1, "windowDurationMins": 10080, "resetsAt": 5678],
                "secondary": NSNull()
            ]]
        ]
        let snapshot = try QuotaParser.snapshot(from: response, now: Date(timeIntervalSince1970: 10))
        XCTAssertEqual(snapshot.weekly.remainingPercent, 99)
        XCTAssertEqual(snapshot.energyLevel, .lively)
    }

    func testParserKeepsWeeklyWindowFromLegacyPair() throws {
        let response: [String: Any] = [
            "result": ["rateLimits": [
                "primary": ["usedPercent": 11, "windowDurationMins": 300, "resetsAt": 1234],
                "secondary": ["usedPercent": 61, "windowDurationMins": 10080, "resetsAt": 5678]
            ]]
        ]
        let snapshot = try QuotaParser.snapshot(from: response, now: Date(timeIntervalSince1970: 10))
        XCTAssertEqual(snapshot.weekly.remainingPercent, 39)
        XCTAssertEqual(snapshot.energyLevel, .drowsy)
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
                    "primary": ["usedPercent": 1, "windowDurationMins": 10080],
                    "secondary": NSNull()
                ],
                "rateLimitsByLimitId": [
                    "codex": [
                        "limitId": "codex",
                        "primary": ["usedPercent": 0, "windowDurationMins": 10080],
                        "secondary": NSNull()
                    ]
                ]
            ]
        ]

        let snapshot = try QuotaParser.snapshot(from: response)
        XCTAssertEqual(snapshot.weekly.remainingPercent, 99)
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

    func testMascotOffsetKeepsBarsAbovePetWhenPersistedDragFieldsUpdateOutOfStep() {
        let resolved = CodexStateReader.resolvedAnchorOrigin(
            storedWindowOrigin: NSPoint(x: 1_000, y: 400),
            // The absolute anchor has already moved, while the stored window
            // origin still belongs to the previous drag frame.
            storedAnchorOrigin: NSPoint(x: 1_263, y: 658),
            mascotOffset: NSPoint(x: 223, y: 198),
            liveWindowOrigin: NSPoint(x: 1_040, y: 460)
        )

        XCTAssertEqual(resolved, NSPoint(x: 1_263, y: 658))
    }

    func testAnchorResolutionFallsBackToStoredAnchorOffset() {
        let resolved = CodexStateReader.resolvedAnchorOrigin(
            storedWindowOrigin: NSPoint(x: 1_000, y: 400),
            storedAnchorOrigin: NSPoint(x: 1_223, y: 598),
            mascotOffset: nil,
            liveWindowOrigin: NSPoint(x: 1_040, y: 460)
        )

        XCTAssertEqual(resolved, NSPoint(x: 1_263, y: 658))
    }

    func testCurrentCodexStateSchemaRecoversMascotRectFromNativeWindows() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let stateURL = root.appendingPathComponent(".codex-global-state.json")
        let configURL = root.appendingPathComponent("config.toml")
        try #"{"electron-avatar-overlay-open":true,"electron-avatar-overlay-bounds":{"x":1197,"y":643,"displayBounds":{"x":0,"y":0,"width":1470,"height":956},"displayId":1,"placement":"top-end"}}"#
            .write(to: stateURL, atomically: true, encoding: .utf8)
        try "avatar-overlay-mascot-width-px = 105\n"
            .write(to: configURL, atomically: true, encoding: .utf8)
        let reader = CodexStateReader(
            stateURL: stateURL,
            configURL: configURL,
            windowsProvider: {
                [
                    CodexWindowSnapshot(
                        id: 1,
                        ownerName: "ChatGPT",
                        name: "Codex",
                        layer: 3,
                        bounds: NSRect(x: 1058, y: 643, width: 384, height: 114)
                    ),
                    CodexWindowSnapshot(
                        id: 2,
                        ownerName: "ChatGPT",
                        name: "Codex Pet Mascot Effect",
                        layer: 2,
                        bounds: NSRect(x: 1137, y: 583, width: 225, height: 234)
                    )
                ]
            }
        )

        let state = try reader.read()

        XCTAssertTrue(state.isOpen)
        XCTAssertEqual(state.anchor?.x, 1197)
        XCTAssertEqual(state.anchor?.y, 643)
        XCTAssertEqual(state.anchor?.width, 105)
        XCTAssertEqual(state.anchor?.height, 114)
    }

    func testCurrentCodexStateUsesLiveWindowsForEveryDragFrame() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let stateURL = root.appendingPathComponent(".codex-global-state.json")
        let configURL = root.appendingPathComponent("config.toml")
        try #"{"electron-avatar-overlay-open":true,"electron-avatar-overlay-bounds":{"x":1197,"y":643,"displayBounds":{"x":0,"y":0,"width":1470,"height":956}}}"#
            .write(to: stateURL, atomically: true, encoding: .utf8)
        try "avatar-overlay-mascot-width-px = 105\n"
            .write(to: configURL, atomically: true, encoding: .utf8)
        let reader = CodexStateReader(
            stateURL: stateURL,
            configURL: configURL,
            windowsProvider: {
                [
                    CodexWindowSnapshot(
                        id: 1,
                        ownerName: "ChatGPT",
                        name: "Codex",
                        layer: 3,
                        bounds: NSRect(x: 1081, y: 632, width: 384, height: 114)
                    ),
                    CodexWindowSnapshot(
                        id: 2,
                        ownerName: "ChatGPT",
                        name: "Codex Pet Mascot Effect",
                        layer: 2,
                        bounds: NSRect(x: 1160, y: 572, width: 225, height: 234)
                    )
                ]
            }
        )

        let state = try reader.read()

        XCTAssertEqual(state.anchor?.x, 1220)
        XCTAssertEqual(state.anchor?.y, 632)
        XCTAssertEqual((state.anchor?.x ?? 0) - 1197, 23)
        XCTAssertEqual((state.anchor?.y ?? 0) - 643, -11)
    }

    func testShadowlessRootWindowKeepsStableMascotOffsetDuringDrag() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let stateURL = root.appendingPathComponent(".codex-global-state.json")
        let configURL = root.appendingPathComponent("config.toml")
        try #"{"electron-avatar-overlay-open":true,"electron-avatar-overlay-bounds":{"x":1197,"y":643,"displayBounds":{"x":0,"y":0,"width":1470,"height":956}}}"#
            .write(to: stateURL, atomically: true, encoding: .utf8)
        try "avatar-overlay-mascot-width-px = 105\n"
            .write(to: configURL, atomically: true, encoding: .utf8)
        var rootOrigin = NSPoint(x: 1058, y: 643)
        let reader = CodexStateReader(
            stateURL: stateURL,
            configURL: configURL,
            windowsProvider: {
                [CodexWindowSnapshot(
                    id: 1,
                    ownerName: "ChatGPT",
                    name: "Codex",
                    layer: 3,
                    bounds: NSRect(origin: rootOrigin, size: NSSize(width: 384, height: 114))
                )]
            }
        )

        XCTAssertEqual(try reader.read().anchor?.x, 1197)
        XCTAssertEqual(try reader.read().anchor?.y, 643)

        rootOrigin = NSPoint(x: 1081, y: 632)
        let moved = try reader.read()
        XCTAssertEqual(moved.anchor?.x, 1220)
        XCTAssertEqual(moved.anchor?.y, 632)
    }

    func testUsageTextFormatsMillions() {
        XCTAssertEqual(UsageFooterFormatter.dailyTokensText(1_234_567), "Today 1.23M")
        XCTAssertEqual(UsageFooterFormatter.dailyTokensText(423_545_334), "Today 423.55M")
        XCTAssertEqual(UsageFooterFormatter.dailyTokensText(nil), "Today —")
        XCTAssertEqual(UsageFooterFormatter.dailyTokensValueText(1_234_567), "1.23M")
        XCTAssertEqual(UsageFooterFormatter.dailyTokensValueText(nil), "—")
    }

    func testDailyTokenReaderMatchesWidgetAggregationAndReadsAppendsIncrementally() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let sessions = root.appendingPathComponent("sessions", isDirectory: true)
        let archived = root.appendingPathComponent("archived_sessions", isDirectory: true)
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: archived, withIntermediateDirectories: true)
        let file = sessions.appendingPathComponent("rollout-session.jsonl")
        let firstToday = tokenLine(
            timestamp: "2026-07-10T16:01:00.000Z",
            total: 150,
            last: 50
        )
        let initial = [
            tokenLine(timestamp: "2026-07-10T15:59:00.000Z", total: 100, last: 100),
            firstToday,
            #"{"timestamp":"2026-07-10T16:03:00.000Z","type":"event_msg","payload":{"type":"user_message"}}"#,
            tokenLine(timestamp: "2026-07-10T16:04:00.000Z", total: 220, last: 70),
            tokenLine(timestamp: "2026-07-11T05:00:00.000Z", total: 1_219, last: 999)
        ].joined(separator: "\n") + "\n"
        try Data(initial.utf8).write(to: file)
        try Data((firstToday + "\n").utf8).write(
            to: archived.appendingPathComponent("rollout-duplicate.jsonl")
        )

        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 8 * 60 * 60))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-11T04:00:00Z"))
        let reader = DailyTokenUsageReader(
            sessionsRoot: sessions,
            archivedSessionsRoot: archived,
            calendar: calendar
        )

        XCTAssertEqual(try reader.read(at: now), 120)

        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        _ = try handle.seekToEnd()
        try handle.write(contentsOf: Data((
            tokenLine(timestamp: "2026-07-11T04:01:00.000Z", total: 250, last: 30) + "\n"
        ).utf8))
        let later = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-11T04:02:00Z"))
        XCTAssertEqual(try reader.read(at: later), 150)
    }

    func testDailyTokenReaderUsesLastRequestForFirstEventSeenToday() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("rollout-new-session.jsonl")
        try Data((
            tokenLine(timestamp: "2026-07-10T16:01:00.000Z", total: 5_000, last: 90) + "\n"
        ).utf8).write(to: file)

        let timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 8 * 60 * 60))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-07-11T04:00:00Z"))
        let reader = DailyTokenUsageReader(sessionsRoot: root, calendar: calendar)

        XCTAssertEqual(try reader.read(at: now), 90)
    }

    func testQuotaSnapshotExpiresInsteadOfPresentingStaleValuesAsCurrent() {
        let snapshot = QuotaSnapshot(
            weekly: QuotaWindow(usedPercent: 3, windowDurationMins: 10080, resetsAt: nil),
            fetchedAt: Date(timeIntervalSince1970: 100)
        )
        XCTAssertTrue(snapshot.isFresh(at: Date(timeIntervalSince1970: 219), maxAge: 120))
        XCTAssertFalse(snapshot.isFresh(at: Date(timeIntervalSince1970: 220), maxAge: 120))
    }

    func testVisibleDataRefreshesTogetherEveryMinute() {
        XCTAssertEqual(OverlayController.dataRefreshInterval, 60)
    }

    func testCodexStateCacheIsShortEnoughForPetVisibilityChanges() {
        XCTAssertLessThanOrEqual(CodexStateReader.stateCacheInterval, 0.25)
    }

    func testPetWindowTrackerKeepsOnlyFloatingCodexWindows() {
        XCTAssertTrue(CodexPetWindowTracker.isPetWindowCandidate(
            CodexWindowSnapshot(
                id: 1,
                ownerName: "ChatGPT",
                name: "Codex Pet Mascot Effect",
                layer: 2,
                bounds: NSRect(x: 100, y: 100, width: 225, height: 234)
            )
        ))
        XCTAssertFalse(CodexPetWindowTracker.isPetWindowCandidate(
            CodexWindowSnapshot(
                id: 2,
                ownerName: "ChatGPT",
                name: "ChatGPT",
                layer: 0,
                bounds: NSRect(x: 0, y: 0, width: 1400, height: 900)
            )
        ))
    }

    func testShadowlessPreferencePreservesOtherCodexStateAndRestoresOriginalValue() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let stateURL = root.appendingPathComponent(".codex-global-state.json")
        let backupURL = root.appendingPathComponent("plugin-state/original-rendering.json")
        let initial: [String: Any] = [
            "electron-avatar-overlay-open": true,
            CodexAppearancePreference.persistedAtomsKey: [
                "another-setting": "preserved",
                CodexAppearancePreference.atomKey: false
            ]
        ]
        try JSONSerialization.data(withJSONObject: initial)
            .write(to: stateURL, options: .atomic)
        let preference = CodexAppearancePreference(stateURL: stateURL, backupURL: backupURL)

        XCTAssertTrue(try preference.ensureShadowlessPet(minimumFileAge: 0))
        var updated = try jsonObject(at: stateURL)
        var atoms = try XCTUnwrap(
            updated[CodexAppearancePreference.persistedAtomsKey] as? [String: Any]
        )
        XCTAssertEqual(atoms[CodexAppearancePreference.atomKey] as? Bool, true)
        XCTAssertEqual(atoms["another-setting"] as? String, "preserved")
        XCTAssertEqual(updated["electron-avatar-overlay-open"] as? Bool, true)

        try preference.restoreOriginalPreference()
        updated = try jsonObject(at: stateURL)
        atoms = try XCTUnwrap(
            updated[CodexAppearancePreference.persistedAtomsKey] as? [String: Any]
        )
        XCTAssertEqual(atoms[CodexAppearancePreference.atomKey] as? Bool, false)
        XCTAssertEqual(atoms["another-setting"] as? String, "preserved")
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupURL.path))
    }

    func testProtocolFailureRebuildsLongLivedCodexSession() {
        XCTAssertTrue(QuotaError.invalidResponse("token_revoked").requiresSessionRestart)
        XCTAssertTrue(QuotaError.timeout.requiresSessionRestart)
        XCTAssertTrue(QuotaError.launchFailed("ended").requiresSessionRestart)
        XCTAssertFalse(QuotaError.unstableSnapshot.requiresSessionRestart)
    }

    func testClientRecoversFromRevokedTokenByStartingFreshAppServer() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let counter = root.appendingPathComponent("launch-count")
        let binary = root.appendingPathComponent("mock-codex")
        let quotedCounter = counter.path.replacingOccurrences(of: "'", with: "'\\''")
        let script = """
        #!/bin/zsh
        counter='\(quotedCounter)'
        instance=0
        if [[ -f "$counter" ]]; then
          instance="$(<"$counter")"
        fi
        (( instance += 1 ))
        print -r -- "$instance" > "$counter"

        while IFS= read -r line; do
          if [[ "$line" == *'"method":"initialize"'* ]]; then
            print -r -- '{"id":1,"result":{}}'
          elif [[ "$line" == *rateLimits*read* ]]; then
            id="$(print -r -- "$line" | /usr/bin/sed -E 's/.*"id":([0-9]+).*/\\1/')"
            if [[ "$instance" -eq 1 ]]; then
              print -r -- "{\\"id\\":$id,\\"error\\":{\\"code\\":-32603,\\"message\\":\\"token_revoked\\"}}"
            else
              print -r -- "{\\"id\\":$id,\\"result\\":{\\"rateLimits\\":{\\"limitId\\":\\"codex\\",\\"primary\\":{\\"usedPercent\\":50,\\"windowDurationMins\\":10080,\\"resetsAt\\":1784780190},\\"secondary\\":null}}}"
            fi
          fi
        done
        """
        try script.write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755],
            ofItemAtPath: binary.path
        )

        let client = try CodexAppServerClient(environment: ["CODEX_BINARY": binary.path])
        let snapshot = try client.fetchRateLimits(timeout: 2)

        XCTAssertEqual(snapshot.weekly.remainingPercent, 50)
        XCTAssertEqual(
            try String(contentsOf: counter).trimmingCharacters(in: .whitespacesAndNewlines),
            "2"
        )
    }

    func testSnapshotContinuityRejectsTheIntermittentResetWindow() {
        let accepted = QuotaSnapshot(
            weekly: QuotaWindow(usedPercent: 9, windowDurationMins: 10080, resetsAt: 1_784_329_400),
            fetchedAt: Date()
        )
        let next = QuotaSnapshot(
            weekly: QuotaWindow(usedPercent: 10, windowDurationMins: 10080, resetsAt: 1_784_329_400),
            fetchedAt: Date()
        )
        let intermittent = QuotaSnapshot(
            weekly: QuotaWindow(usedPercent: 0, windowDurationMins: 10080, resetsAt: 1_784_334_686),
            fetchedAt: Date()
        )
        let regressedSameWindow = QuotaSnapshot(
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
        manager.apply(level: .drowsy)

        XCTAssertTrue(try String(contentsOf: config).contains("custom:sample-pet\""))
        XCTAssertEqual(try Data(contentsOf: petDir.appendingPathComponent("spritesheet.webp")), Data("drained-state".utf8))
        XCTAssertEqual(reloads, 1)

        manager.apply(level: .drowsy)
        XCTAssertEqual(reloads, 1, "The same level must not rewrite or reload the pet every refresh")

        try Data("updated-drowsy-state".utf8).write(
            to: sourceDir.appendingPathComponent("spritesheet.webp"),
            options: .atomic
        )
        manager.apply(level: .drowsy)
        XCTAssertEqual(
            try Data(contentsOf: petDir.appendingPathComponent("spritesheet.webp")),
            Data("updated-drowsy-state".utf8)
        )
        XCTAssertEqual(reloads, 2, "A replaced asset must reload even when its level number is unchanged")
    }

    func testThreeStateRuntimeMapsAnOlderFiveLevelPackToFiveThreeOne() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent("config.toml")
        let packDir = root.appendingPathComponent("packs/sample-pet", isDirectory: true)
        let levelsDir = packDir.appendingPathComponent("levels", isDirectory: true)
        let petDir = root.appendingPathComponent("pets/sample-pet", isDirectory: true)
        try FileManager.default.createDirectory(at: levelsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: petDir, withIntermediateDirectories: true)
        try "selected-avatar-id = \"custom:sample-pet\"\n".write(
            to: config,
            atomically: true,
            encoding: .utf8
        )
        try """
        {"schemaVersion":2,"petID":"sample-pet","levels":{"1":"levels/1.webp","2":"levels/2.webp","3":"levels/3.webp","4":"levels/4.webp","5":"levels/5.webp"}}
        """.write(to: packDir.appendingPathComponent("pack.json"), atomically: true, encoding: .utf8)
        for level in 1...5 {
            try Data("level-\(level)".utf8).write(
                to: packDir.appendingPathComponent("levels/\(level).webp"),
                options: .atomic
            )
        }

        var reloads = 0
        let manager = EnergyPackManager(
            configURL: config,
            packsRoot: root.appendingPathComponent("packs"),
            petsRoot: root.appendingPathComponent("pets"),
            stateRoot: root.appendingPathComponent("state"),
            reloadAvatar: { reloads += 1 }
        )

        manager.apply(level: .lively)
        XCTAssertEqual(try Data(contentsOf: petDir.appendingPathComponent("spritesheet.webp")), Data("level-5".utf8))
        manager.apply(level: .drowsy)
        XCTAssertEqual(try Data(contentsOf: petDir.appendingPathComponent("spritesheet.webp")), Data("level-3".utf8))
        manager.apply(level: .sleepy)
        XCTAssertEqual(try Data(contentsOf: petDir.appendingPathComponent("spritesheet.webp")), Data("level-1".utf8))
        XCTAssertEqual(reloads, 3)
    }

    func testEnergyPackMigratesLegacySelectionIntoSinglePet() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent("config.toml")
        let packDir = root.appendingPathComponent("packs/sample-pet", isDirectory: true)
        let sourceDir = packDir.appendingPathComponent("levels/3", isDirectory: true)
        try FileManager.default.createDirectory(at: sourceDir, withIntermediateDirectories: true)
        try "selected-avatar-id = \"custom:sample-pet-energy-4\"\n".write(to: config, atomically: true, encoding: .utf8)
        try """
        {"schemaVersion":2,"petID":"sample-pet","levels":{"3":"levels/3/spritesheet.webp"},"legacyPetIDs":{"4":"sample-pet-energy-4"}}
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
        manager.apply(level: .drowsy)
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

    private func jsonObject(at url: URL) throws -> [String: Any] {
        let data = try Data(contentsOf: url)
        return try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
    }

    private func tokenLine(timestamp: String, total: Int64, last: Int64) -> String {
        """
        {"timestamp":"\(timestamp)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":\(total)},"last_token_usage":{"total_tokens":\(last)}}}}
        """
    }
}
