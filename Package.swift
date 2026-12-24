// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Dimwit",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "Dimwit", targets: ["Dimwit"])
    ],
    targets: [
        .executableTarget(
            name: "Dimwit",
            exclude: [
                "Resources/AppIcon.icns",
                "Resources/AppIcon.png"
            ],
            resources: [
                .copy("Resources/sample_floorplan.json")
            ]
        )
    ]
)
