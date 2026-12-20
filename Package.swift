// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "XM6Menu",
    platforms: [.macOS("27.0")],
    targets: [
        // C module exposing the vendored libmdr / libmdr-bt headers. The static
        // libraries themselves are produced by scripts/build-libmdr.sh.
        .target(
            name: "CMDR",
            linkerSettings: [
                .unsafeFlags(["-Lbuild/libmdr/lib"]),
                .linkedLibrary("mdr"),
                .linkedLibrary("mdr-bt"),
                .linkedLibrary("fmt"),
                .linkedLibrary("c++"),
                .linkedFramework("IOBluetooth"),
                .linkedFramework("Foundation"),
            ]
        ),
        .testTarget(name: "CMDRTests", dependencies: ["CMDR"]),

        // Pure Swift: model, link state machine and the store the UI observes.
        .target(name: "HeadphoneKit"),
        .testTarget(name: "HeadphoneKitTests", dependencies: ["HeadphoneKit"]),

        // The only Swift code that touches the libmdr C API.
        .target(name: "MDRBridge", dependencies: ["CMDR", "HeadphoneKit"]),
        .testTarget(name: "MDRBridgeTests", dependencies: ["MDRBridge", "CMDR", "HeadphoneKit"]),

        // The menu bar app.
        .executableTarget(name: "XM6Menu", dependencies: ["HeadphoneKit", "MDRBridge"]),

        // Diagnostic tool: talks to the real headset and writes a report.
        .executableTarget(
            name: "XM6Probe",
            dependencies: ["CMDR", "MDRBridge", "HeadphoneKit"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
