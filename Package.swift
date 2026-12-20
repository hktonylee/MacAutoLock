// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MacAutoLock",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "MacAutoLock"),
        .testTarget(name: "MacAutoLockTests", dependencies: ["MacAutoLock"])
    ]
)
