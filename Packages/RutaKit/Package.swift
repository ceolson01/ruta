// swift-tools-version: 6.2
//
// RutaKit holds almost all of Ruta's code, split into three modules:
//
//   RutaCore      Pure value types, algorithms, and the protocols ("ports") the
//                 other layers implement. No AppKit, no Accessibility, no I/O.
//   RutaPlatform  Adapters that talk to macOS: Accessibility (AX), NSWorkspace,
//                 NSScreen, a mouse event monitor and window-server hit test, file
//                 storage, login items.
//   RutaFeatures  Use cases: turning a command into window moves, undo, cycling,
//                 marked windows. Depends only on RutaCore's ports, so it is tested
//                 against fakes.
//
// Dependency direction: RutaPlatform → RutaCore ← RutaFeatures. Only the app
// target sees all three and wires concrete adapters into the use cases.

import PackageDescription

/// Language features shared by every target. Swift 6 mode already turns on
/// complete concurrency checking; these upcoming features are the ones Apple's
/// "approachable concurrency" setting enables, plus two that make code clearer.
let sharedSwiftSettings: [SwiftSetting] = [
    // `nonisolated async` functions run on the caller's actor instead of hopping
    // to the global pool, which removes a whole class of surprising Sendable errors.
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    // A type isolated to an actor (such as `@MainActor`) can conform to a protocol
    // without marking each requirement `nonisolated`; the conformance is isolated too.
    .enableUpcomingFeature("InferIsolatedConformances"),
    // Require the `any` keyword for existential protocol types (`any WindowProviding`).
    .enableUpcomingFeature("ExistentialAny"),
    // A file only sees members of modules it imports itself.
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "RutaKit",
    platforms: [.macOS(.v26)],
    products: [
        .library(name: "RutaCore", targets: ["RutaCore"]),
        .library(name: "RutaPlatform", targets: ["RutaPlatform"]),
        .library(name: "RutaFeatures", targets: ["RutaFeatures"]),
    ],
    targets: [
        .target(
            name: "RutaCore",
            swiftSettings: sharedSwiftSettings
        ),
        .target(
            name: "RutaPlatform",
            dependencies: ["RutaCore"],
            swiftSettings: sharedSwiftSettings,
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement"),
            ]
        ),
        .target(
            name: "RutaFeatures",
            dependencies: ["RutaCore"],
            // Use cases own app state that SwiftUI observes, so they live on the
            // main actor by default. Slow work (Accessibility IPC) happens behind
            // the async ports, off the main thread.
            swiftSettings: sharedSwiftSettings + [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(
            name: "RutaCoreTests",
            dependencies: ["RutaCore"],
            swiftSettings: sharedSwiftSettings
        ),
        .testTarget(
            name: "RutaPlatformTests",
            dependencies: ["RutaPlatform", "RutaCore"],
            swiftSettings: sharedSwiftSettings
        ),
        .testTarget(
            name: "RutaFeaturesTests",
            dependencies: ["RutaFeatures", "RutaCore"],
            swiftSettings: sharedSwiftSettings + [.defaultIsolation(MainActor.self)]
        ),
    ],
    swiftLanguageModes: [.v6]
)
