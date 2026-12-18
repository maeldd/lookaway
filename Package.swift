// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Lookaway",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Lookaway",
            path: "Sources/Lookaway",
            linkerSettings: [
                .linkedFramework("CoreMotion"),
                .linkedFramework("Carbon"),
                .linkedFramework("ServiceManagement"),
            ]
        )
    ]
)
