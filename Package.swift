// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "WinMacNav", platforms: [.macOS(.v14)], targets: [
    .executableTarget(name: "WinMacNav"),
    .executableTarget(name: "WinMacNavKeyboardPreset"),
    .testTarget(name: "WinMacNavTests", dependencies: ["WinMacNav"])
])
