// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LegiLocal",
    defaultLocalization: "fr",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "LegiLocal", targets: ["LegiLocal"])
    ],
    targets: [
        .executableTarget(
            name: "LegiLocal",
            path: "Sources/LegiLocal",
            linkerSettings: [
                .linkedLibrary("sqlite3")
            ]
        )
    ]
)
