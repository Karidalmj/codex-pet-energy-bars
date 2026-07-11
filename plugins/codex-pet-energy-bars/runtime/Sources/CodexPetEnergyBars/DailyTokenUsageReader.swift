import Foundation

/// Adds up the same token-count metadata as the local CodexQuota widget:
/// `last_token_usage.total_tokens`, grouped by the event's local calendar day.
/// Conversation content is never inspected.
final class DailyTokenUsageReader: @unchecked Sendable {
    private static let tokenCountNeedle = Data(#""token_count""#.utf8)

    private struct TokenEvent: Hashable {
        let timestamp: Date
        let lastTotalTokens: Int64
        let cumulativeTotalTokens: Int64
        let limitID: String

        var duplicateKey: DuplicateKey {
            DuplicateKey(
                milliseconds: Int64((timestamp.timeIntervalSince1970 * 1_000).rounded()),
                lastTotalTokens: lastTotalTokens,
                cumulativeTotalTokens: cumulativeTotalTokens,
                limitID: limitID
            )
        }
    }

    private struct DuplicateKey: Hashable {
        let milliseconds: Int64
        let lastTotalTokens: Int64
        let cumulativeTotalTokens: Int64
        let limitID: String
    }

    private struct FileState {
        var offset: UInt64 = 0
        var trailingData = Data()
        var events: [TokenEvent] = []
    }

    let sessionsRoot: URL
    let archivedSessionsRoot: URL?
    private let logRoots: [URL]
    private let fileManager: FileManager
    private var calendar: Calendar
    private let lock = NSLock()
    private var currentDayStart: Date?
    private var fileStates: [String: FileState] = [:]
    private let fractionalTimestampFormatter: ISO8601DateFormatter
    private let timestampFormatter: ISO8601DateFormatter

    init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileManager: FileManager = .default,
        calendar: Calendar = .current
    ) {
        let home = environment["CODEX_HOME"]
            ?? NSString(string: "~/.codex").expandingTildeInPath
        let codexRoot = URL(fileURLWithPath: home, isDirectory: true)
        let sessions = codexRoot.appendingPathComponent("sessions", isDirectory: true)
        let archived = codexRoot.appendingPathComponent("archived_sessions", isDirectory: true)
        sessionsRoot = sessions
        archivedSessionsRoot = archived
        logRoots = [sessions, archived]
        self.fileManager = fileManager
        self.calendar = calendar

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        fractionalTimestampFormatter = fractional

        let wholeSeconds = ISO8601DateFormatter()
        wholeSeconds.formatOptions = [.withInternetDateTime]
        timestampFormatter = wholeSeconds
    }

    init(
        sessionsRoot: URL,
        archivedSessionsRoot: URL? = nil,
        fileManager: FileManager = .default,
        calendar: Calendar
    ) {
        self.sessionsRoot = sessionsRoot
        self.archivedSessionsRoot = archivedSessionsRoot
        self.logRoots = [sessionsRoot, archivedSessionsRoot].compactMap { $0 }
        self.fileManager = fileManager
        self.calendar = calendar

        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        fractionalTimestampFormatter = fractional

        let wholeSeconds = ISO8601DateFormatter()
        wholeSeconds.formatOptions = [.withInternetDateTime]
        timestampFormatter = wholeSeconds
    }

    /// Returns the local Codex token usage from today's 00:00 through `now`.
    func read(at now: Date = Date()) throws -> Int64 {
        lock.lock()
        defer { lock.unlock() }

        let dayStart = calendar.startOfDay(for: now)
        guard let dayEnd = calendar.date(byAdding: .day, value: 1, to: dayStart) else {
            return 0
        }
        if currentDayStart != dayStart {
            currentDayStart = dayStart
            fileStates.removeAll(keepingCapacity: true)
        }

        let keys: [URLResourceKey] = [
            .isRegularFileKey,
            .contentModificationDateKey,
            .fileSizeKey
        ]
        var existingPaths = Set<String>()

        for root in logRoots where fileManager.fileExists(atPath: root.path) {
            guard let enumerator = fileManager.enumerator(
                at: root,
                includingPropertiesForKeys: keys,
                options: [.skipsHiddenFiles, .skipsPackageDescendants]
            ) else { continue }

            for case let url as URL in enumerator {
                guard url.pathExtension == "jsonl",
                      url.lastPathComponent.hasPrefix("rollout-") else { continue }
                let values = try? url.resourceValues(forKeys: Set(keys))
                guard values?.isRegularFile == true else { continue }
                let path = url.standardizedFileURL.path
                existingPaths.insert(path)

                let wasAlreadyTracked = fileStates[path] != nil
                guard wasAlreadyTracked || (values?.contentModificationDate ?? .distantPast) >= dayStart else {
                    continue
                }

                var state = fileStates[path] ?? FileState()
                let fileSize = UInt64(max(0, values?.fileSize ?? 0))
                if fileSize < state.offset {
                    state = FileState()
                }
                try ingestNewData(
                    from: url,
                    into: &state,
                    dayStart: dayStart,
                    dayEnd: dayEnd
                )
                fileStates[path] = state
            }
        }

        fileStates = fileStates.filter { existingPaths.contains($0.key) }
        var seen = Set<DuplicateKey>()
        var total: Int64 = 0
        for event in fileStates.values.flatMap(\.events) {
            guard event.timestamp >= dayStart, event.timestamp <= now else { continue }
            guard seen.insert(event.duplicateKey).inserted else { continue }
            total += event.lastTotalTokens
        }
        return max(0, total)
    }

    private func ingestNewData(
        from url: URL,
        into state: inout FileState,
        dayStart: Date,
        dayEnd: Date
    ) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        try handle.seek(toOffset: state.offset)
        let appended = try handle.readToEnd() ?? Data()
        state.offset += UInt64(appended.count)
        guard !appended.isEmpty || !state.trailingData.isEmpty else { return }

        var combined = state.trailingData
        combined.append(appended)
        let parts = combined.split(separator: 0x0A, omittingEmptySubsequences: false)
        guard parts.count > 1 else {
            state.trailingData = combined
            return
        }

        for line in parts.dropLast() where !line.isEmpty {
            if let event = parseLine(Data(line)),
               event.timestamp >= dayStart,
               event.timestamp < dayEnd {
                state.events.append(event)
            }
        }
        if combined.last == 0x0A {
            state.trailingData = Data()
        } else if let last = parts.last {
            state.trailingData = Data(last)
        }
    }

    private func parseLine(_ data: Data) -> TokenEvent? {
        guard
            data.range(of: Self.tokenCountNeedle) != nil,
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            root["type"] as? String == "event_msg",
            let payload = root["payload"] as? [String: Any],
            payload["type"] as? String == "token_count",
            let info = payload["info"] as? [String: Any],
            let lastUsage = info["last_token_usage"] as? [String: Any],
            let last = Self.integer(lastUsage["total_tokens"]),
            last > 0,
            let rawTimestamp = root["timestamp"] as? String,
            let timestamp = parseTimestamp(rawTimestamp)
        else { return nil }

        let totalUsage = info["total_token_usage"] as? [String: Any]
        let cumulative = Self.integer(totalUsage?["total_tokens"]) ?? 0
        let rateLimits = (payload["rate_limits"] as? [String: Any])
            ?? (root["rate_limits"] as? [String: Any])
        let limitID = rateLimits?["limit_id"] as? String ?? ""
        return TokenEvent(
            timestamp: timestamp,
            lastTotalTokens: last,
            cumulativeTotalTokens: cumulative,
            limitID: limitID
        )
    }

    private func parseTimestamp(_ value: String) -> Date? {
        fractionalTimestampFormatter.date(from: value) ?? timestampFormatter.date(from: value)
    }

    private static func integer(_ value: Any?) -> Int64? {
        if let number = value as? NSNumber { return number.int64Value }
        if let string = value as? String { return Int64(string) }
        return nil
    }
}

enum UsageFooterFormatter {
    static func dailyTokensText(_ tokens: Int64?) -> String {
        guard let tokens else { return "Today —" }
        return String(
            format: "Today %.2fM",
            locale: Locale(identifier: "en_US_POSIX"),
            Double(max(0, tokens)) / 1_000_000
        )
    }

    static func fiveHourResetText(
        _ timestamp: TimeInterval?,
        timeZone: TimeZone = .current
    ) -> String {
        guard let timestamp else { return "5H —" }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents(
            [.hour, .minute],
            from: Date(timeIntervalSince1970: timestamp)
        )
        guard let hour = components.hour, let minute = components.minute else { return "5H —" }
        return String(format: "5H %02d:%02d", hour, minute)
    }
}
