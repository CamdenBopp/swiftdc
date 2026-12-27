import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 218 (X04). `xrefs --data <name>` lists the functions that read,
/// write or take the address of a global (globaldata.c,
/// globaldataalias.s). `xrefs -f _gCounter` answered "No function
/// matched" for a global that exists.
private let footer = "// Listed: accesses at exactly the symbol's address. An access at an offset inside it, "
    + "through an index, or through a pointer is not listed, so an empty list is not proof of no access."

private func dataReport(_ image: String, _ needle: String, json: Bool = false) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let machO = try BinaryLoader.load(path: path)
    let disassembler = Disassembler()
    let symbols = DataCrossReferences.symbols(in: machO) { disassembler.demangledSymbol($0) }
    let targets = Set(DataCrossReferences.matches(symbols, needle: needle).map(\.address))
    let functions = await withStableDependencies {
        await disassembler.disassembleStreaming(machO: machO) { DataCrossReferences.references(of: $0, to: targets) }
    }
    let text = DataCrossReferences.render(needle: needle, symbols: symbols, functions: functions, json: json)
    // Addresses move with the fixture's layout; the report's shape does not.
    return text.replacingOccurrences(of: "0x[0-9a-f]+", with: "0xN", options: .regularExpression)
}

@Test func aGlobalsReadersWritersAndAddressTakersAreListedIfPresent() async throws {
    guard let report = try await dataReport("libGlobalData.dylib", "gCounter") else { return }
    #expect(report == """
    gCounter  0xN  (_gCounter)
      writes (2):
        0xN  _writeCounter
        0xN  _storeAndPassPage
      reads (1):
        0xN  _readCounter
      addresses taken (1):
        0xN  _addressOfCounter

    \(footer)
    """)
}

/// `gPair[1] = v` and `gPair[i] = v` are not at gPair's address, so
/// gPair has no listed write; the footer says a list is not exhaustive.
@Test func anInteriorOrIndexedAccessIsNotListedIfPresent() async throws {
    guard let report = try await dataReport("libGlobalData.dylib", "gPair") else { return }
    #expect(report == """
    gPair  0xN  (_gPair)
      writes (0):
      reads (0):
      addresses taken (1):
        0xN  _writeIndexed

    \(footer)
    """)
}

/// One `stp` at gLeft writes gLeft and the next word, gRight; one `ldp`
/// reads both. Only gLeft's address is formed.
@Test func aPairAccessTouchesBothWordsIfPresent() async throws {
    guard let report = try await dataReport("libGlobalData.dylib", "gRight") else { return }
    #expect(report == """
    gRight  0xN  (_gRight)
      writes (1):
        0xN  _writeBoth
      reads (1):
        0xN  _readBoth
      addresses taken (0):

    \(footer)
    """)
    let left = try #require(try await dataReport("libGlobalData.dylib", "gLeft"))
    #expect(left.contains("  addresses taken (2):\n    0xN  _writeBoth\n    0xN  _readBoth"), "\(left)")
}

@Test func twoSymbolsOnOneWordReportTheSameSitesIfPresent() async throws {
    guard let report = try await dataReport("libGlobalData.dylib", "gFirstName") else { return }
    #expect(report == """
    gFirstName  0xN  (_gFirstName)
      same address as _gSecondName
      writes (1):
        0xN  _writeAliased
      reads (0):
      addresses taken (0):

    \(footer)
    """)
}

/// An absent symbol, a const outside the variable sections and a static
/// the stripped copy lost are "not matched", with the count searched.
@Test(arguments: [
    ("libGlobalData.dylib", "noSuchGlobal", 9), ("libGlobalData.dylib", "kLimit", 9),
    ("libGlobalData.dylib", "gCustom", 9), ("libGlobalData.stripped.dylib", "gPrivate", 8),
])
func anUnmatchedNameSaysHowManySymbolsWereSearchedIfPresent(image: String, needle: String, count: Int) async throws {
    guard let report = try await dataReport(image, needle) else { return }
    #expect(report == "// No data symbol matched '\(needle)' among \(count) in __data, __bss and __common.")
}

@Test func aSwiftGlobalIsFoundByItsDemangledNameIfPresent() async throws {
    guard let report = try await dataReport("libGlobalDataSwift.dylib", "GlobalDataSwift.total") else { return }
    let lines = report.components(separatedBy: "\n")
    #expect(lines.first == "GlobalDataSwift.total : Swift.Int  0xN  (_$s15GlobalDataSwift5totalSivp)", "\(report)")
    #expect(report.contains("  writes (1):\n    0xN  GlobalDataSwift.writeTotal(Swift.Int) -> ()"), "\(report)")
}

@Test func theJSONReportCarriesEachKindIfPresent() async throws {
    guard let report = try await dataReport("libGlobalData.dylib", "gCounter", json: true) else { return }
    let rows = try jsonPayload(report, "symbols", schema: .xrefsData)
    #expect(rows.count == 1)
    let row = try #require(rows.first)
    #expect(row["name"] as? String == "gCounter")
    #expect(row["symbol"] as? String == "_gCounter")
    func functions(_ key: String) -> [String] { (row[key] as? [[String: String]] ?? []).compactMap { $0["function"] } }
    #expect(functions("writes") == ["_writeCounter", "_storeAndPassPage"])
    #expect(functions("reads") == ["_readCounter"])
    #expect(functions("addresses") == ["_addressOfCounter"])
    let none = try #require(try await dataReport("libGlobalData.dylib", "noSuchGlobal", json: true))
    // Nothing matched is the same document with no symbols.
    #expect(try jsonPayload(none, "symbols", schema: .xrefsData).isEmpty)
}

/// An image whose table names no data symbol reads differently from a
/// name that matched none of them.
@Test func noDataSymbolsAndNoMatchReadDifferently() {
    let none = DataCrossReferences.render(needle: "g", symbols: [], functions: [], json: false)
    #expect(none == "// No data symbol matched 'g': the symbol table names nothing in __data, __bss or __common.")
    let other = DataSymbol(address: 0x10, symbol: "_h", name: "h")
    let unmatched = DataCrossReferences.render(needle: "g", symbols: [other], functions: [], json: false)
    #expect(unmatched == "// No data symbol matched 'g' among 1 in __data, __bss and __common.")
    #expect(DataCrossReferences.matches([other], needle: "H") == [other])
    #expect(DataCrossReferences.matches([other], needle: "_h") == [other])
}

/// The command path: the same report through the built binary, and
/// `--data` refused beside another query.
@Test func theXrefsCommandAnswersADataQueryIfPresent() async throws {
    let binary = URL(fileURLWithPath: ".build/debug/swiftdc")
    let fixture = "Fixtures/Sample/libGlobalData.dylib"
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
    let answer = try run(["xrefs", fixture, "--data", "gCounter"])
    #expect(answer.status == 0)
    let expected = try #require(try await dataReport("libGlobalData.dylib", "gCounter"))
    #expect(answer.output.replacingOccurrences(of: "0x[0-9a-f]+", with: "0xN", options: .regularExpression)
        .trimmingCharacters(in: .newlines) == expected)
    #expect(try run(["xrefs", fixture, "--data", "gCounter", "--unreferenced"]).status != 0)
    #expect(try run(["xrefs", fixture, "--data", "gCounter", "-f", "writeCounter"]).status != 0)
    #expect(try run(["xrefs", fixture, "--data", " "]).status != 0)
    #expect(try run(["xrefs", fixture]).status != 0)
}

/// Each symbol lists only the sites at its own address, each under its
/// own kind, in site order across functions.
@Test func aReportSortsSitesByAddressUnderTheirSymbolAndKind() {
    let g = DataSymbol(address: 0x100, symbol: "_g", name: "g")
    let h = DataSymbol(address: 0x108, symbol: "_gh", name: "gh")
    let later = FunctionDataReferences(startAddress: 0x40, name: "later", sites: [
        .init(address: 0x44, target: 0x100, kind: .write), .init(address: 0x48, target: 0x108, kind: .read),
    ])
    let earlier = FunctionDataReferences(startAddress: 0x20, name: "earlier", sites: [
        .init(address: 0x24, target: 0x100, kind: .write), .init(address: 0x28, target: 0x100, kind: .address),
    ])
    let report = DataCrossReferences.render(needle: "g", symbols: [g, h], functions: [later, earlier], json: false)
    #expect(report == """
    g  0x100  (_g)
      writes (2):
        0x24  earlier
        0x44  later
      reads (0):
      addresses taken (1):
        0x28  earlier

    gh  0x108  (_gh)
      writes (0):
      reads (1):
        0x48  later
      addresses taken (0):

    \(footer)
    """)
}

/// The symbols come back in address order whatever order the table's
/// dictionary had, and a function keeps only the sites it was asked for.
@Test func symbolsAreSortedAndOnlyTheAskedSitesAreKeptIfPresent() async throws {
    let path = "Fixtures/Sample/libGlobalData.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let machO = try BinaryLoader.load(path: path)
    let symbols = DataCrossReferences.symbols(in: machO) { _ in nil }
    #expect(symbols.count == 9)
    #expect(symbols.map(\.address) == symbols.map(\.address).sorted())
    #expect(symbols.filter { $0.name.hasSuffix("Name") }.map(\.symbol) == ["_gFirstName", "_gSecondName"])
    let right = try #require(symbols.first { $0.symbol == "_gRight" })
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let both = try #require(functions.first { $0.displayName == "_writeBoth" })
    let kept = DataCrossReferences.references(of: both, to: [right.address])
    #expect(kept.sites.map(\.target) == [right.address])
    #expect(kept.sites.map(\.kind) == [.write])
    #expect(DataCrossReferences.references(of: both, to: []).sites.isEmpty)
}
