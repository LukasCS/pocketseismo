// swift-tools-version:6.0
import PackageDescription

// SeismoKit: the signal processing of PocketSeismo (filtering, STA/LTA event trigger, magnitude estimate).
// Pure Swift with no Apple frameworks, so it builds and tests on Linux, and the iOS app in App/ uses it unchanged.
let package = Package(
    name: "PocketSeismo",
    products: [
        .library(name: "SeismoKit", targets: ["SeismoKit"]),
        .executable(name: "seismo-record", targets: ["seismo-record"]),
    ],
    targets: [
        .target(name: "SeismoKit"),
        .executableTarget(name: "seismo-record", dependencies: ["SeismoKit"]),
        .testTarget(name: "SeismoKitTests", dependencies: ["SeismoKit"], resources: [.copy("Fixtures")]),
    ]
)
