// swift-tools-version: 6.2
//
// swiftdc-ghidra: drive Ghidra from Swift, so swiftdc's analysis can
// improve Ghidra's output without writing Java. The Ghidra API is called
// through swift-java's JNI bindings (`SwiftJava`), declared in Swift in
// `Sources/GhidraKit`. A separate package, so the decompiler itself never
// depends on swift-java or a JDK.
//
// Build with a JDK the bindings can find (Ghidra 12.2 runs on JDK 21+):
//   JAVA_HOME=$(brew --prefix openjdk@25)/libexec/openjdk.jdk/Contents/Home \
//     swift build --package-path Tools/GhidraBridge
import PackageDescription

let package = Package(
    name: "GhidraBridge",
    platforms: [.macOS(.v15)],
    products: [
        .executable(name: "swiftdc-ghidra", targets: ["swiftdc-ghidra"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.5.0"),
        // swiftdc itself, for the analysis the bridge hands to Ghidra.
        .package(name: "compiler", path: "../.."),
        // The root package's interim forks (see its Package.swift). A
        // dependency's own top-level pins do not reach the package that
        // depends on it, and without these the identity conflict resolves
        // to upstream p-x9, whose aligned reads swiftdc does not use.
        .package(url: "https://github.com/CamdenBopp/swift-binary-parse-support.git",
                 revision: "7334d3457d121ea9f629dee9694a36da88ca2df7"),
        .package(url: "https://github.com/CamdenBopp/swift-fileio.git",
                 revision: "a6ca6a863421bf4c418ccb794819a631bd0610ec"),
        .package(url: "https://github.com/CamdenBopp/swift-fileio-extra.git",
                 revision: "6ef740eac03748b6de54736e36ac71d7ffacf273"),
    ],
    targets: [
        .target(
            name: "GhidraKit",
            dependencies: [
                .product(name: "SwiftDecompilerCore", package: "compiler"),
                .product(name: "SwiftJava", package: "swift-java"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "swiftdc-ghidra",
            dependencies: [
                "GhidraKit",
                .product(name: "SwiftJava", package: "swift-java"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Optional: the root package's suite and the integration gate never
        // build this package. Run with `Tools/test.sh ghidra`.
        .testTarget(
            name: "GhidraKitTests",
            // The tests run the CLI as a child process, so it is built first.
            dependencies: ["GhidraKit", "swiftdc-ghidra"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
