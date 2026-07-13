import Foundation

final class JSONLineInbox: @unchecked Sendable {
    private let condition = NSCondition()
    private var responses: [Int: [String: Any]] = [:]
    private var buffer = Data()

    func ingest(_ data: Data) {
        condition.lock()
        defer { condition.unlock() }
        buffer.append(data)

        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[..<newline]
            buffer.removeSubrange(...newline)
            guard
                !line.isEmpty,
                let object = try? JSONSerialization.jsonObject(with: Data(line)) as? [String: Any],
                let id = object["id"] as? NSNumber
            else { continue }
            responses[id.intValue] = object
            condition.broadcast()
        }
    }

    func wait(for id: Int, timeout: TimeInterval) throws -> [String: Any] {
        let deadline = Date().addingTimeInterval(timeout)
        condition.lock()
        defer { condition.unlock() }

        while responses[id] == nil {
            if !condition.wait(until: deadline) {
                throw QuotaError.timeout
            }
        }
        return responses.removeValue(forKey: id)!
    }
}

private final class AppServerSession {
    let process: Process
    let input: Pipe
    let output: Pipe
    let inbox: JSONLineInbox

    init(process: Process, input: Pipe, output: Pipe, inbox: JSONLineInbox) {
        self.process = process
        self.input = input
        self.output = output
        self.inbox = inbox
    }
}

final class CodexAppServerClient: @unchecked Sendable {
    let codexBinary: URL
    private let lock = NSLock()
    private var session: AppServerSession?
    private var nextRequestID = 2
    private var lastAcceptedSnapshot: QuotaSnapshot?

    init(environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        guard let binary = Self.findCodexBinary(environment: environment) else {
            throw QuotaError.codexBinaryNotFound
        }
        codexBinary = binary
    }

    deinit {
        lock.lock()
        stopSession()
        lock.unlock()
    }

    func fetchRateLimits(timeout: TimeInterval = 12) throws -> QuotaSnapshot {
        lock.lock()
        defer { lock.unlock() }

        var lastError: Error = QuotaError.timeout
        for attempt in 0..<2 {
            do {
                try ensureSession(timeout: timeout)
                let snapshot = try fetchStableSnapshot(timeout: timeout)
                lastAcceptedSnapshot = snapshot
                return snapshot
            } catch {
                lastError = error
                if shouldRestartSession(after: error) {
                    stopSession()
                }
                if attempt == 0 {
                    Thread.sleep(forTimeInterval: 0.35)
                }
            }
        }
        throw lastError
    }

    private func ensureSession(timeout: TimeInterval) throws {
        if let session, session.process.isRunning {
            return
        }
        stopSession()

        let process = Process()
        let input = Pipe()
        let output = Pipe()
        let inbox = JSONLineInbox()

        process.executableURL = codexBinary
        process.arguments = ["app-server"]
        process.standardInput = input
        process.standardOutput = output
        // Protocol errors arrive as JSON-RPC responses on stdout. Discard the
        // child's diagnostic stream so an unread stderr pipe can never block it.
        process.standardError = FileHandle.nullDevice

        output.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            if !data.isEmpty { inbox.ingest(data) }
        }

        do {
            try process.run()
        } catch {
            output.fileHandleForReading.readabilityHandler = nil
            throw QuotaError.launchFailed(error.localizedDescription)
        }

        session = AppServerSession(process: process, input: input, output: output, inbox: inbox)
        nextRequestID = 2

        do {
            try write(
                [
                    "method": "initialize",
                    "id": 1,
                    "params": [
                        "clientInfo": [
                            "name": "codex-pet-energy-bars",
                            "version": "0.1.0"
                        ]
                    ]
                ],
                to: input.fileHandleForWriting
            )
            _ = try inbox.wait(for: 1, timeout: timeout)

            try write(
                ["method": "initialized", "params": [:]],
                to: input.fileHandleForWriting
            )
        } catch {
            stopSession()
            throw error
        }
    }

    private func fetchStableSnapshot(timeout: TimeInterval) throws -> QuotaSnapshot {
        let first = try requestSnapshot(timeout: timeout)

        if let accepted = lastAcceptedSnapshot {
            if first.representsSameWindows(as: accepted) {
                if first.doesNotRegress(from: accepted) {
                    return first
                }
                Thread.sleep(forTimeInterval: 0.25)
                let confirmation = try requestSnapshot(timeout: timeout)
                if confirmation.representsSameWindows(as: accepted),
                   confirmation.doesNotRegress(from: accepted) {
                    return confirmation
                }
                throw QuotaError.unstableSnapshot
            }

            // A real reset remains visible on the next reads. The intermittent
            // startup/backend snapshot that caused 99/100 flips does not.
            var candidate = first
            for _ in 0..<2 {
                Thread.sleep(forTimeInterval: 0.25)
                let confirmation = try requestSnapshot(timeout: timeout)
                if confirmation.representsSameWindows(as: accepted),
                   confirmation.doesNotRegress(from: accepted) {
                    return confirmation
                }
                guard confirmation.representsSameWindows(as: candidate) else {
                    throw QuotaError.unstableSnapshot
                }
                candidate = confirmation
            }
            return candidate
        }

        // On first launch, require three consecutive reads from the same weekly
        // reset window before showing a percentage. This prevents an isolated
        // reset response from becoming the initial state.
        var candidate = first
        var consecutiveReadCount = 1
        for _ in 0..<8 {
            Thread.sleep(forTimeInterval: 0.2)
            let next = try requestSnapshot(timeout: timeout)
            if next.representsSameWindows(as: candidate), next.doesNotRegress(from: candidate) {
                consecutiveReadCount += 1
                if consecutiveReadCount == 3 {
                    return next
                }
            } else {
                consecutiveReadCount = 1
            }
            candidate = next
        }
        throw QuotaError.unstableSnapshot
    }

    private func requestSnapshot(timeout: TimeInterval) throws -> QuotaSnapshot {
        guard let session, session.process.isRunning else {
            throw QuotaError.launchFailed("Codex app-server session ended")
        }
        let requestID = nextRequestID
        nextRequestID += 1

        try write(
            ["method": "account/rateLimits/read", "id": requestID],
            to: session.input.fileHandleForWriting
        )
        let response = try session.inbox.wait(for: requestID, timeout: timeout)
        if let error = response["error"] {
            throw QuotaError.invalidResponse(String(describing: error))
        }
        return try QuotaParser.snapshot(from: response)
    }

    private func shouldRestartSession(after error: Error) -> Bool {
        guard let quotaError = error as? QuotaError else { return true }
        switch quotaError {
        case .invalidResponse, .unstableSnapshot:
            return false
        case .codexBinaryNotFound, .launchFailed, .timeout:
            return true
        }
    }

    private func stopSession() {
        guard let session else { return }
        self.session = nil
        session.output.fileHandleForReading.readabilityHandler = nil
        try? session.input.fileHandleForWriting.close()
        if session.process.isRunning {
            session.process.terminate()
            session.process.waitUntilExit()
        }
        try? session.output.fileHandleForReading.close()
    }

    private func write(_ object: [String: Any], to handle: FileHandle) throws {
        var data = try JSONSerialization.data(withJSONObject: object)
        data.append(0x0A)
        try handle.write(contentsOf: data)
    }

    static func findCodexBinary(environment: [String: String]) -> URL? {
        let fileManager = FileManager.default
        var candidates: [String] = []
        if let explicit = environment["CODEX_BINARY"], !explicit.isEmpty {
            candidates.append(explicit)
        }
        candidates += [
            "/Applications/ChatGPT.app/Contents/Resources/codex",
            "/Applications/Codex.app/Contents/Resources/codex",
            NSString(string: "~/.codex/plugins/.plugin-appserver/codex").expandingTildeInPath,
            "/opt/homebrew/bin/codex",
            "/usr/local/bin/codex"
        ]
        return candidates.first(where: { fileManager.isExecutableFile(atPath: $0) }).map(URL.init(fileURLWithPath:))
    }
}
