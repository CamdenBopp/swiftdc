import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 216 (X02). `xrefs --selector <name>` lists where a selector is
/// sent, through its stub or through objc_msgSend with its selref in x1,
/// and where its selref is loaded (selxrefs.m, selxrefsold.m,
/// selxrefsraw.s). `xrefs -f 'objc_msgSend$ping:'` found the stub's
/// callers only.
private func selectorReport(_ image: String, _ selector: String, json: Bool = false) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let machO = try BinaryLoader.load(path: path)
    let disassembler = Disassembler()
    let index = SelectorCrossReferences.index(in: machO, disassembler: disassembler)
    let functions = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) {
            SelectorCrossReferences.references(of: $0, index: index, selectors: [selector])
        }
    }
    let text = SelectorCrossReferences.render(needle: selector, index: index, functions: functions, json: json)
    // Addresses move with the fixture's layout; the report's shape does not.
    return text.replacingOccurrences(of: "0x[0-9a-f]+", with: "0xN", options: .regularExpression)
}

/// Three kinds of send (stub, selref, `[super ping:]`) and the loads that are no send: `reference` returns
/// the SEL, and `unknownDispatcher` calls a pointer nothing names.
@Test func aSelectorsSendsAndLoadsAreListedIfPresent() async throws {
    guard let report = try await selectorReport("libSelXrefs.dylib", "ping:") else { return }
    #expect(report == """
    ping:
      selref 0xN
      stub 0xN
      sends (4):
        0xN  _viaStub  (stub)
        0xN  _viaSelref  (selref)
        0xN  _tailSelref  (selref)
        0xN  -[SY ping:]  (super)
      selref loads (5):
        0xN  _reference
        0xN  _viaSelref
        0xN  _tailSelref
        0xN  -[SY ping:]
        0xN  _unknownDispatcher

    \(SelectorCrossReferences.footer)
    """)
}

/// Another selector's sites are not this one's, and a selref nothing
/// loads is a selector that exists with no site.
@Test func aSelectorWithNoSiteStillExistsIfPresent() async throws {
    guard let pong = try await selectorReport("libSelXrefs.dylib", "pong") else { return }
    #expect(pong == """
    pong
      selref 0xN
      stub 0xN
      sends (1):
        0xN  _other  (stub)
      selref loads (0):

    \(SelectorCrossReferences.footer)
    """)
    for unsent in ["unusedSel", "lonely"] {
        let report = try #require(try await selectorReport("libSelXrefs.dylib", unsent))
        #expect(report == "\(unsent)\n  selref 0xN\n  sends (0):\n  selref loads (0):\n\n\(SelectorCrossReferences.footer)")
    }
}

/// A name that is no selector of the image, an inexact name, and an image
/// with no selectors each say which.
@Test func anUnknownSelectorSaysWhyIfPresent() async throws {
    guard let inexact = try await selectorReport("libSelXrefs.dylib", "ping") else { return }
    #expect(inexact == "// No selector 'ping' among the 4 this image refers to. The name must match exactly. Containing it: ping:.")
    #expect(try await selectorReport("libSelXrefs.dylib", "nope")
            == "// No selector 'nope' among the 4 this image refers to. The name must match exactly.")
    guard let none = try await selectorReport("libGlobalData.dylib", "ping:") else { return }
    #expect(none == "// No selector matched 'ping:': the image has no selector references (__objc_selrefs or selector stubs).")
}

@Test func theSelectorReportHasAJSONFormIfPresent() async throws {
    guard let text = try await selectorReport("libSelXrefs.dylib", "ping:", json: true) else { return }
    let row = try #require(try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    #expect(row["selector"] as? String == "ping:")
    #expect(row["referenced"] as? Bool == true)
    #expect((row["selrefs"] as? [String])?.count == 1)
    #expect((row["stubs"] as? [String])?.count == 1)
    let sends = try #require(row["sends"] as? [[String: String]])
    #expect(sends.map { "\($0["function"] ?? "") \($0["via"] ?? "")" } == ["_viaStub stub", "_viaSelref selref", "_tailSelref selref", "-[SY ping:] super"])
    let loads = try #require(row["loads"] as? [[String: String]])
    #expect(loads.compactMap { $0["function"] } == ["_reference", "_viaSelref", "_tailSelref", "-[SY ping:]", "_unknownDispatcher"])
    let missing = try #require(try await selectorReport("libSelXrefs.dylib", "nope", json: true))
    let none = try #require(try JSONSerialization.jsonObject(with: Data(missing.utf8)) as? [String: Any])
    #expect(none["referenced"] as? Bool == false)
    #expect((none["sends"] as? [Any])?.isEmpty == true)
}

/// A function keeps only the sites of the selectors asked for, and
/// forming a selref's address is no load of it.
@Test func onlyTheNamedSelectorsSitesAreKeptIfPresent() async throws {
    let path = "Fixtures/Sample/libSelXrefs.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let disassembler = Disassembler()
    let index = SelectorCrossReferences.index(in: machO, disassembler: disassembler)
    let functions = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) {
            SelectorCrossReferences.references(of: $0, index: index, selectors: ["pong"])
        }
    }
    let kept = functions.filter { !$0.sites.isEmpty }
    #expect(kept.map(\.name) == ["_other"])
    #expect(kept.first?.sites.map(\.selector) == ["pong"])
    #expect(kept.first?.sites.map(\.kind) == [.stubSend])
    let ping = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) {
            SelectorCrossReferences.references(of: $0, index: index, selectors: ["ping:"])
        }
    }
    // Sites kept for two selectors report under their own selector only.
    let both = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) {
            SelectorCrossReferences.references(of: $0, index: index, selectors: ["ping:", "pong"])
        }
    }
    let pong = SelectorCrossReferences.render(needle: "pong", index: index, functions: both, json: false)
    #expect(pong.contains("  sends (1):\n") && pong.contains("  selref loads (0):\n"), "\(pong)")
    #expect(try #require(ping.first { $0.name == "_addressOfSelref" }).sites.isEmpty)
    #expect(try #require(ping.first { $0.name == "_viaSelref" }).sites.map(\.kind) == [.load, .selrefSend])
}

/// The command path: the same report through the built binary, and
/// `--selector` refused beside another query.
@Test func theXrefsCommandAnswersASelectorQueryIfPresent() async throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    let fixture = "Fixtures/Sample/libSelXrefs.dylib"
    guard FileManager.default.fileExists(atPath: binary.path), FileManager.default.fileExists(atPath: fixture) else { return }
    func run(_ arguments: [String]) throws -> (status: Int32, output: String) {
        let pipe = Pipe()
        let process = Process()
        process.executableURL = binary
        process.arguments = arguments
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }
    let answer = try run(["xrefs", fixture, "--selector", "ping:"])
    #expect(answer.status == 0)
    let expected = try #require(try await selectorReport("libSelXrefs.dylib", "ping:"))
    #expect(answer.output.replacingOccurrences(of: "0x[0-9a-f]+", with: "0xN", options: .regularExpression)
        .trimmingCharacters(in: .newlines) == expected)
    let unknown = try run(["xrefs", fixture, "--selector", "nope"])
    #expect(unknown.status == 0)
    #expect(unknown.output.hasPrefix("// No selector 'nope' among the 4"))
    #expect(try run(["xrefs", fixture, "--selector", "ping:", "--unreferenced"]).status != 0)
    #expect(try run(["xrefs", fixture, "--selector", "ping:", "-f", "viaStub"]).status != 0)
    #expect(try run(["xrefs", fixture, "--selector", "ping:", "--data", "g"]).status != 0)
    #expect(try run(["xrefs", fixture, "--selector", " "]).status != 0)
}
