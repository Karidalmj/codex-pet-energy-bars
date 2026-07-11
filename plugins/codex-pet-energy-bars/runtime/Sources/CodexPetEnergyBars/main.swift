import AppKit
import Foundation

func printSnapshot() throws {
    let snapshot = try CodexAppServerClient().fetchRateLimits()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    let data = try encoder.encode(snapshot)
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

if CommandLine.arguments.contains("--once") {
    do {
        try printSnapshot()
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if let index = CommandLine.arguments.firstIndex(of: "--render-preview"),
   CommandLine.arguments.indices.contains(index + 1) {
    do {
        try PreviewRenderer.render(to: URL(fileURLWithPath: CommandLine.arguments[index + 1]))
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if CommandLine.arguments.contains("--restore-base-pet") {
    do {
        try EnergyPackManager().restoreBasePet()
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if CommandLine.arguments.contains("--migrate-energy-packs") {
    do {
        try EnergyPackManager().migrateLegacySelection()
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if CommandLine.arguments.contains("--reload-avatar") {
    AvatarRendererReloader.reload()
    exit(EXIT_SUCCESS)
}

if let index = CommandLine.arguments.firstIndex(of: "--set-energy-level"),
   CommandLine.arguments.indices.contains(index + 1),
   let rawValue = Int(CommandLine.arguments[index + 1]),
   let level = EnergyLevel(rawValue: rawValue) {
    EnergyPackManager().apply(level: level)
    exit(EXIT_SUCCESS)
}

let application = NSApplication.shared
let delegate = OverlayController()
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
