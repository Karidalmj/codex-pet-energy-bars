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

func printColors(_ colors: EnergyColorConfiguration) throws {
    FileHandle.standardOutput.write(try colors.encodedData())
}

func printTodayTokens() throws {
    let tokens = try DailyTokenUsageReader().read()
    let data = try JSONSerialization.data(
        withJSONObject: [
            "display": UsageFooterFormatter.dailyTokensText(tokens),
            "todayTokens": tokens
        ],
        options: [.prettyPrinted, .sortedKeys]
    )
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

func printPetAnchor() throws {
    let state = try CodexStateReader().read()
    var output: [String: Any] = ["isOpen": state.isOpen]
    if let anchor = state.anchor {
        output["anchor"] = [
            "x": anchor.x,
            "y": anchor.y,
            "width": anchor.width,
            "height": anchor.height
        ]
    } else {
        output["anchor"] = NSNull()
    }
    let data = try JSONSerialization.data(withJSONObject: output, options: [.prettyPrinted, .sortedKeys])
    FileHandle.standardOutput.write(data)
    FileHandle.standardOutput.write(Data("\n".utf8))
}

if let index = CommandLine.arguments.firstIndex(of: "--set-colors"),
   CommandLine.arguments.indices.contains(index + 2) {
    guard let colors = EnergyColorConfiguration(
        weeklyHex: CommandLine.arguments[index + 1],
        todayHex: CommandLine.arguments[index + 2]
    ) else {
        fputs("Colors must be six-digit hex values such as #8C5CF5.\n", stderr)
        exit(EXIT_FAILURE)
    }
    do {
        try colors.save()
        try printColors(colors)
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if CommandLine.arguments.contains("--show-colors") {
    do {
        try printColors(EnergyColorConfiguration.load())
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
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

if CommandLine.arguments.contains("--today-tokens") {
    do {
        try printTodayTokens()
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if CommandLine.arguments.contains("--pet-anchor") {
    do {
        try printPetAnchor()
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

if CommandLine.arguments.contains("--prepare-shadowless-pet") {
    do {
        _ = try CodexAppearancePreference().ensureShadowlessPet(minimumFileAge: 0)
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
}

if CommandLine.arguments.contains("--restore-native-pet-rendering") {
    do {
        try CodexAppearancePreference().restoreOriginalPreference()
        exit(EXIT_SUCCESS)
    } catch {
        fputs("\(error.localizedDescription)\n", stderr)
        exit(EXIT_FAILURE)
    }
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
