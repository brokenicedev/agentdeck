// swift-tools-version: 6.0
import PackageDescription

// Pure logic for AgentDeck: models, parsers, scanning, copying. No SwiftUI.
// The app target lives in AgentDeck.xcodeproj and links the AgentDeckKit product.
let package = Package(
    name: "AgentDeckKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "AgentDeckKit", targets: ["AgentDeckKit"]),
    ],
    targets: [
        .target(name: "AgentDeckKit"),
        .testTarget(name: "AgentDeckKitTests", dependencies: ["AgentDeckKit"]),
    ]
)
