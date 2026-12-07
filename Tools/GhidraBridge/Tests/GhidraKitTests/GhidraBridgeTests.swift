// Optional tests for the bridge. Nothing in the root package builds or
// runs them: `Tools/test.sh ghidra` does. They return early (pass) when
// Ghidra or the fixture is missing, as the root suite's `…IfPresent`
// tests do.
//
// Ghidra runs in a child process, the built `swiftdc-ghidra`. The JVM
// cannot start inside the test runner: JNI_CreateJavaVM faults with
// SIGBUS in CodeHeap::allocate there, on a cooperative thread and on an
// 8 MB thread alike, while the CLI starts it on its main thread.
import Foundation
import Testing
@testable import GhidraKit

private let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()

private let ghidraHome = ProcessInfo.processInfo.environment["GHIDRA_INSTALL_DIR"]
    ?? "/opt/homebrew/opt/ghidra/libexec"
private let utilityJar = "\(ghidraHome)/Ghidra/Framework/Utility/lib/Utility.jar"

/// The CLI beside the test bundle, in the same products directory. The
/// test image's own path comes from dladdr: the runner does not list the
/// bundle in `Bundle.allBundles`.
private var cli: String? {
    var info = Dl_info()
    guard dladdr(#dsohandle, &info) != 0, let image = info.dli_fname else { return nil }
    var url = URL(fileURLWithPath: String(cString: image))
    while url.pathExtension != "xctest", url.path != "/" { url.deleteLastPathComponent() }
    let candidate = url.deletingLastPathComponent().appendingPathComponent("swiftdc-ghidra").path
    return FileManager.default.isExecutableFile(atPath: candidate) ? candidate : nil
}

@Test func aGhidraNameKeepsItsShapeAndLosesOnlySpaces() {
    #expect(GhidraSession.ghidraSafe("type metadata accessor for M.T") == "type_metadata_accessor_for_M.T")
    #expect(GhidraSession.ghidraSafe("M.f<A>(A, Swift.Int) -> (A, Swift.Int)")
            == "M.f<A>(A,_Swift.Int)_->_(A,_Swift.Int)")
}

private struct Run {
    /// Ghidra's name for each decompiled function, by entry.
    var names: [UInt64: String] = [:]
    var stdout = ""
    var stderr = ""
}

private func run(_ arguments: [String]) throws -> Run {
    let executable = try #require(cli, "swiftdc-ghidra is not built beside the test bundle")
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = ["--ghidra", ghidraHome] + arguments
    let out = Pipe(), err = Pipe()
    process.standardOutput = out
    process.standardError = err
    try process.run()
    // Read both pipes while it runs, so neither fills and blocks it.
    nonisolated(unsafe) var errData = Data()
    let errDone = DispatchSemaphore(value: 0)
    DispatchQueue.global().async { errData = err.fileHandleForReading.readDataToEndOfFile(); errDone.signal() }
    let outData = out.fileHandleForReading.readDataToEndOfFile()
    errDone.wait()
    process.waitUntilExit()
    var result = Run(stdout: String(decoding: outData, as: UTF8.self),
                     stderr: String(decoding: errData, as: UTF8.self))
    try #require(process.terminationStatus == 0,
                 "swiftdc-ghidra \(arguments) exited \(process.terminationStatus):\n\(result.stderr.suffix(2000))")
    for line in result.stdout.split(separator: "\n") where line.hasPrefix("// ") {
        guard let at = line.range(of: " @ 0x", options: .backwards),
              let entry = UInt64(line[at.upperBound...], radix: 16) else { continue }
        result.names[entry] = String(line[line.index(line.startIndex, offsetBy: 3)..<at.lowerBound])
    }
    return result
}

/// The `swiftdc-ghidra: commented …, renamed …` line's numbers.
private func counts(_ stderr: String) throws -> [String: Int] {
    let line = try #require(stderr.split(separator: "\n").first { $0.hasPrefix("swiftdc-ghidra: ") }, "\(stderr.suffix(2000))")
    var result: [String: Int] = [:]
    for part in line.dropFirst("swiftdc-ghidra: ".count).split(separator: ",") {
        let words = part.split(separator: " ")
        if let value = words.last.flatMap({ Int($0) }) { result[words.dropLast().joined(separator: " ")] = value }
    }
    return result
}

/// `abi-source-oracle` stripped: Ghidra knows only `FUN_…` names and
/// thunks shown under their target's name; swiftdc names some of them
/// from Swift metadata. Two value-witness thunks are ABIVec2's witnesses,
/// each a `b` to ABITwoWords's.
@Test func swiftdcFactsReachGhidraOnlyWhereGhidraMadeTheNameUpIfPresent() async throws {
    let original = repoRoot.appendingPathComponent("Fixtures/Sample/abi-source-oracle").path
    guard FileManager.default.fileExists(atPath: utilityJar),
          FileManager.default.fileExists(atPath: original) else { return }

    let work = FileManager.default.temporaryDirectory.appendingPathComponent("ghidra-bridge-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: work) }
    let stripped = work.appendingPathComponent("stripped").path
    try FileManager.default.copyItem(atPath: original, toPath: stripped)
    for (tool, arguments) in [("/usr/bin/strip", [stripped]), ("/usr/bin/codesign", ["-f", "-s", "-", stripped])] {
        let process = try Process.run(URL(fileURLWithPath: tool), arguments: arguments)
        process.waitUntilExit()
        try #require(process.terminationStatus == 0, "\(tool) failed")
    }
    let facts = try await SwiftdcFunction.analyze(stripped)
    let named = Dictionary(facts.compactMap { f in f.name.map { (f.entry, $0) } }, uniquingKeysWith: { a, _ in a })
    let project = work.appendingPathComponent("project").path

    // A name Ghidra took from a symbol is never replaced.
    #expect(try counts(run(["--quiet", original]).stderr)["renamed"] == 0)

    let before = try run(["--plain", stripped]).names
    let annotated = try run(["--project", project, stripped])
    let after = annotated.names
    let tally = try counts(annotated.stderr)
    #expect(tally["swiftdc-only"] == 0, "\(tally)")
    #expect((tally["renamed"] ?? 0) > 0, "\(tally)")
    #expect(Set(after.keys) == Set(before.keys))

    let changed = after.keys.sorted().filter { before[$0] != after[$0] }
    #expect(changed.count == tally["renamed"], "changed \(changed.map { String($0, radix: 16) })")
    // Each function whose name changed shows swiftdc's name for its own
    // entry, never a placeholder and never another function's name.
    for entry in changed {
        let name = try #require(named[entry], "0x\(String(entry, radix: 16)) renamed without a swiftdc name")
        #expect(after[entry] == GhidraSession.ghidraSafe(name), "0x\(String(entry, radix: 16))")
        #expect(after[entry]?.hasPrefix("sub_") == false)
    }
    // A thunk shown under its target's name is renamed too.
    #expect(changed.contains { before[$0]?.hasPrefix("FUN_") == false },
            "no thunk renamed: \(changed.map { before[$0] ?? "" })")
    // A function swiftdc names nothing keeps Ghidra's name.
    for (entry, name) in before where named[entry] == nil {
        #expect(after[entry] == name, "0x\(String(entry, radix: 16))")
    }
    // Every function swiftdc found carries its render above Ghidra's C.
    let first = try #require(facts.first)
    let header = try #require(first.structured.split(separator: "\n").first)
    #expect(annotated.stdout.components(separatedBy: "/* swiftdc:").count - 1 == facts.count)
    #expect(annotated.stdout.contains(String(header)), "\(header)")

    // The saved project holds the annotated program.
    let reopened = try run(["--reopen", "--project", project, stripped])
    #expect(reopened.names == after)
    #expect(reopened.stdout.components(separatedBy: "/* swiftdc:").count - 1 == facts.count)
}
