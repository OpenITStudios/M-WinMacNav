// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "WinMacNav", platforms: [.macOS(.v14)], targets: [
    .target(name: "CPUTemperature", linkerSettings: [.linkedFramework("CoreFoundation")]),
    .executableTarget(name: "WinMacNav", dependencies: ["CPUTemperature"]),
    .testTarget(name: "WinMacNavTests", dependencies: ["WinMacNav"])
])
