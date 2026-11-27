// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AgentDeck",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "AgentDeck", targets: ["AgentDeck"]),
        .library(name: "AgentDeckKit", targets: ["AgentDeckKit"]),
    ],
    targets: [
        // Logica pura: modelli, parser, scansione, copia. Nessuna dipendenza da SwiftUI.
        .target(name: "AgentDeckKit"),
        // App SwiftUI.
        .executableTarget(name: "AgentDeck", dependencies: ["AgentDeckKit"]),
        .testTarget(name: "AgentDeckKitTests", dependencies: ["AgentDeckKit"]),
    ]
)
