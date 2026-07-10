// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CodexPetEnergyBars",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "codex-pet-energy-bars", targets: ["CodexPetEnergyBars"])
    ],
    targets: [
        .executableTarget(
            name: "CodexPetEnergyBars",
            path: "plugins/codex-pet-energy-bars/runtime/Sources/CodexPetEnergyBars"
        ),
        .testTarget(
            name: "CodexPetEnergyBarsTests",
            dependencies: ["CodexPetEnergyBars"],
            path: "Tests/CodexPetEnergyBarsTests"
        )
    ]
)
