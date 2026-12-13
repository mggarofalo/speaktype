// swift-tools-version:5.9
import PackageDescription

// Times the app's own WhisperCPP wrapper (the code the app ships), as opposed
// to bench/warmup, which calls the C API directly.
let package = Package(
    name: "wrapperbench",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../Vendor/WhisperCPP")],
    targets: [
        .executableTarget(
            name: "wrapperbench", dependencies: [.product(name: "WhisperCPP", package: "WhisperCPP")])
    ]
)
