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

struct CodexAppServerClient {
    let codexBinary: URL

    init(environment: [String: String] = ProcessInfo.processInfo.environment) throws {
        guard let binary = Self.findCodexBinary(environment: environment) else {
            throw QuotaError.codexBinaryNotFound
        }
        codexBinary = binary
    }

    func fetchRateLimits(timeout: TimeInterval = 12) throws -> QuotaSnapshot {
        var lastError: Error = QuotaError.timeout
        for attempt in 0..<2 {
            do {
                return try fetchRateLimitsOnce(timeout: timeout)
            } catch {
                lastError = error
                if attempt == 0 {
                    Thread.sleep(forTimeInterval: 0.35)
                }
            }
        }
        throw lastError
    }

    private func fetchRateLimitsOnce(timeout: TimeInterval) throws -> QuotaSnapshot {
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
            throw QuotaError.launchFailed(error.localizedDescription)
        }

        defer {
            output.fileHandleForReading.readabilityHandler = nil
            try? input.fileHandleForWriting.close()
            if process.isRunning {
                process.terminate()
                process.waitUntilExit()
            }
            try? output.fileHandleForReading.close()
        }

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

        try write(
            ["method": "account/rateLimits/read", "id": 2],
            to: input.fileHandleForWriting
        )
        let response = try inbox.wait(for: 2, timeout: timeout)
        if let error = response["error"] {
            throw QuotaError.invalidResponse(String(describing: error))
        }
        return try QuotaParser.snapshot(from: response)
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
