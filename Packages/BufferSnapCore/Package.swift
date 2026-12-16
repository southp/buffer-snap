// swift-tools-version: 6.0

import PackageDescription

// Pure-Swift app logic shared by the app (and later the widget). No UI frameworks, so `swift test`
// runs it on macOS without a simulator.
let package = Package(
    name: "BufferSnapCore",
    platforms: [
        .iOS(.v18),
        .macOS(.v15),
    ],
    products: [
        .library(name: "BufferSnapCore", targets: ["BufferSnapCore"]),
        // The part that the share extension links, so that nothing which signs in or talks to Buffer is in it.
        .library(name: "BufferSnapInbox", targets: ["BufferSnapInbox"]),
    ],
    targets: [
        .target(name: "BufferSnapInbox"),
        .target(name: "BufferSnapCore", dependencies: ["BufferSnapInbox"]),
        .testTarget(name: "BufferSnapCoreTests", dependencies: ["BufferSnapCore"]),
    ]
)
