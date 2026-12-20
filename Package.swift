// swift-tools-version:5.9
import PackageDescription

// Full data-race checking (as warnings, in the Swift 5 language mode), as in MiniDeck.
let strict: [SwiftSetting] = [.enableExperimentalFeature("StrictConcurrency")]

let package = Package(
    name: "Kosmonavt",
    platforms: [.macOS("26.0")],
    targets: [
        // Pure logic (layout tree, drop zones, screen order, config): no AppKit, checked by core-checks.
        .target(name: "KosmonavtCore", path: "Sources/KosmonavtCore", swiftSettings: strict),
        // C declarations of the private window server and Accessibility calls (Private.swift).
        .target(name: "KosmonavtPrivate", path: "Sources/KosmonavtPrivate"),
        .executableTarget(name: "Kosmonavt", dependencies: ["KosmonavtCore", "KosmonavtPrivate"],
                          path: "Sources/Kosmonavt", swiftSettings: strict),
        // Neither XCTest nor Swift Testing builds with only the Command Line Tools: plain checks instead.
        .executableTarget(name: "core-checks", dependencies: ["KosmonavtCore"],
                          path: "Sources/core-checks", swiftSettings: strict),
    ]
)
