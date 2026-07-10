import Darwin
import Foundation

enum AvatarRendererReloader {
    static func reload() {
        guard let pid = avatarRendererPID(from: processList()) else {
            fputs("codex-pet-energy-bars: avatar renderer not found; animation will update on its next reload\n", stderr)
            return
        }
        if kill(pid_t(pid), SIGTERM) != 0 {
            fputs("codex-pet-energy-bars: could not reload avatar renderer pid \(pid)\n", stderr)
        }
    }

    static func avatarRendererPID(from processList: String) -> Int32? {
        let preferredClientID = ProcessInfo.processInfo.environment["CODEX_AVATAR_RENDERER_CLIENT_ID"] ?? "6"
        let marker = "--renderer-client-id=\(preferredClientID)"
        for line in processList.split(separator: "\n") {
            let text = String(line)
            guard text.contains("Codex (Renderer)"), text.contains(marker) else { continue }
            guard let first = text.split(whereSeparator: { $0 == " " || $0 == "\t" }).first,
                  let pid = Int32(first) else { continue }
            return pid
        }
        return nil
    }

    private static func processList() -> String {
        let process = Process()
        let output = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-axo", "pid=,command="]
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }
}
