// swift-tools-version: 6.2
//
// The end-to-end harness: a small app that owns some windows, and a driver that
// asks Ruta Dev to tile them and checks the result. See README.md.
//
// It's a package of its own, apart from RutaKit, because it has no business in
// the app: nothing here ships, and the app never imports any of it.
//
//   E2ECheck   Pure code: the dump's shape, the expected layouts, and the
//              checks that compare them. No I/O, so unit tests can run it on
//              a hand-written dump.
//   E2EDriver  Launches the host, sends commands to Ruta Dev, waits for dumps.
//   ruta-e2e   The command: a thin main over E2EDriver.
//   WindowHost The host app: opens numbered windows and closes one on request.

import PackageDescription

let sharedSwiftSettings: [SwiftSetting] = [
    .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
    .enableUpcomingFeature("InferIsolatedConformances"),
    .enableUpcomingFeature("ExistentialAny"),
    .enableUpcomingFeature("MemberImportVisibility"),
]

let package = Package(
    name: "RutaE2E",
    platforms: [.macOS(.v26)],
    targets: [
        .target(
            name: "E2ECheck",
            swiftSettings: sharedSwiftSettings
        ),
        .target(
            name: "E2EDriver",
            dependencies: ["E2ECheck"],
            swiftSettings: sharedSwiftSettings
        ),
        .executableTarget(
            name: "ruta-e2e",
            dependencies: ["E2EDriver"],
            swiftSettings: sharedSwiftSettings
        ),
        .executableTarget(
            name: "WindowHost",
            path: "WindowHost",
            exclude: ["Info.plist"],
            swiftSettings: sharedSwiftSettings
        ),
        .testTarget(
            name: "E2ECheckTests",
            dependencies: ["E2ECheck", "E2EDriver"],
            swiftSettings: sharedSwiftSettings
        ),
    ]
)
