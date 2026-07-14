// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "JobSearchKit",
    platforms: [.macOS(.v14)],
    products: [
        .library(name: "JobSearchDomain", targets: ["JobSearchDomain"]),
        .library(name: "JobSearchPersistence", targets: ["JobSearchPersistence"]),
        .library(name: "JobSearchPlatform", targets: ["JobSearchPlatform"]),
        .library(name: "JobSearchAI", targets: ["JobSearchAI"]),
        .library(name: "JobSearchDocuments", targets: ["JobSearchDocuments"]),
        .library(name: "JobSearchDiscovery", targets: ["JobSearchDiscovery"]),
        .library(name: "JobSearchApplications", targets: ["JobSearchApplications"]),
        .library(name: "JobSearchScheduling", targets: ["JobSearchScheduling"]),
        .executable(name: "JobSearchValidation", targets: ["JobSearchValidation"]),
    ],
    dependencies: [
        .package(url: "https://github.com/groue/GRDB.swift.git", exact: "7.11.1"),
        .package(url: "https://github.com/scinfu/SwiftSoup.git", exact: "2.13.6"),
    ],
    targets: [
        .target(name: "JobSearchDomain"),
        .target(
            name: "JobSearchPersistence",
            dependencies: ["JobSearchDomain", .product(name: "GRDB", package: "GRDB.swift")]
        ),
        .target(
            name: "JobSearchPlatform",
            dependencies: ["JobSearchDomain", "SwiftSoup"]
        ),
        .target(
            name: "JobSearchAI",
            dependencies: ["JobSearchDomain"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "JobSearchDocuments",
            dependencies: ["JobSearchDomain", "JobSearchPlatform", "SwiftSoup"]
        ),
        .target(
            name: "JobSearchDiscovery",
            dependencies: ["JobSearchDomain", "JobSearchPlatform", "JobSearchAI", "SwiftSoup"]
        ),
        .target(
            name: "JobSearchApplications",
            dependencies: ["JobSearchDomain", "JobSearchPlatform", "JobSearchDocuments"],
            resources: [.process("Resources")]
        ),
        .target(
            name: "JobSearchScheduling",
            dependencies: ["JobSearchDomain", "JobSearchPersistence"]
        ),
        .executableTarget(
            name: "JobSearchValidation",
            dependencies: [
                "JobSearchDomain", "JobSearchPersistence", "JobSearchPlatform", "JobSearchAI",
                "JobSearchDocuments", "JobSearchDiscovery", "JobSearchApplications", "JobSearchScheduling",
            ]
        ),
        .testTarget(name: "JobSearchDomainTests", dependencies: ["JobSearchDomain"]),
        .testTarget(name: "JobSearchPersistenceTests", dependencies: ["JobSearchPersistence"]),
        .testTarget(name: "JobSearchPlatformTests", dependencies: ["JobSearchPlatform"]),
        .testTarget(name: "JobSearchAITests", dependencies: ["JobSearchAI"]),
        .testTarget(name: "JobSearchDocumentsTests", dependencies: ["JobSearchDocuments"]),
        .testTarget(name: "JobSearchDiscoveryTests", dependencies: ["JobSearchDiscovery"]),
        .testTarget(name: "JobSearchApplicationsTests", dependencies: ["JobSearchApplications"]),
        .testTarget(name: "JobSearchSchedulingTests", dependencies: ["JobSearchScheduling"]),
    ]
)
