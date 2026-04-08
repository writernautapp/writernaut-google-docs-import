// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GoogleDocsImport",
    platforms: [.macOS(.v14)],
    products: [
        .library(
            name: "GoogleDocsImport",
            type: .dynamic,
            targets: ["GoogleDocsImport"]
        ),
    ],
    dependencies: [
        .package(path: "../Writernaut/WriternautKit"),
    ],
    targets: [
        .target(
            name: "GoogleDocsImport",
            dependencies: ["WriternautKit"]
        ),
        .testTarget(
            name: "GoogleDocsImportTests",
            dependencies: ["GoogleDocsImport"]
        ),
    ]
)
