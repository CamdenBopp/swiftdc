import Foundation
import Testing
@testable import SwiftDecompilerCore

/// F7 of docs/STABLE-1.0.md: `swiftdc --version` prints the version and
/// the source revision the binary was built from. The revision is checked
/// against the repository: it names a commit there.
@Test func theVersionNamesTheSourceRevisionIfPresent() throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    guard FileManager.default.fileExists(atPath: binary.path) else { return }
    func output(_ executable: String, _ arguments: [String]) throws -> (status: Int32, text: String) {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        return (process.terminationStatus, text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    let version = try output(binary.path, ["--version"])
    #expect(version.status == 0)
    let match = try #require(
        version.text.wholeMatch(of: #/(\d+\.\d+\.\d+) \((?:([0-9a-f]{12})(\+modified)?|unknown)\)/#), "\(version.text)")
    #expect(match.1 == SwiftDecompiler.version)
    // In a git checkout the revision is a commit of it. A source archive
    // has none and says `unknown`.
    let inCheckout = try output("/usr/bin/git", ["rev-parse", "--is-inside-work-tree"]).text == "true"
    if let revision = match.2 {
        #expect(try output("/usr/bin/git", ["cat-file", "-t", String(revision)]).text == "commit", "\(revision)")
    } else {
        #expect(!inCheckout, "a build from a git checkout says its revision: \(version.text)")
    }
}
