// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CodexPetEnergyBarsRuntime",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "codex-pet-energy-bars", targets: ["CodexPetEnergyBars"])
    ],
    targets: [
        .executableTarget(
            name: "CodexPetEnergyBars",
            path: "Sources/CodexPetEnergyBars"
        )
    ]
)
