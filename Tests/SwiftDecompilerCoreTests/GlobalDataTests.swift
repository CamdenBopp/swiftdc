import Testing
import Foundation
@testable import SwiftDecompilerCore

/// Sprint 215 (X01). A defined global variable's address is named by its
/// symbol: `mem64[&gCounter] = arg0`, not `mem64[0x4000] = arg0`
/// (globaldata.c). The name is the storage's, never its contents.
private func globalDataBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    var bodies: [String: [String]] = [:]
    for function in functions {
        bodies[function.displayName] = function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    return bodies
}

@Test(arguments: [
    ("_writeCounter", "mem64[&gCounter] = arg0"),
    ("_bumpPrivate", "mem64[&gPrivate] = "),
    ("_writeZero", "mem64[&gZero] = arg0"),
])
func aStoreToAGlobalVariableNamesItIfPresent(function: String, statement: String) async throws {
    guard let bodies = try await globalDataBodies("libGlobalData.dylib") else { return }
    let body = try #require(bodies[function], "\(bodies.keys.sorted())")
    #expect(body.filter { $0.hasPrefix(statement) }.count == 1, "\(body)")
}

@Test func aGlobalVariablesAddressIsNamedAsAValueIfPresent() async throws {
    guard let bodies = try await globalDataBodies("libGlobalData.dylib") else { return }
    let body = try #require(bodies["_addressOfCounter"])
    #expect(body.filter { $0.contains("&gCounter") }.count == 1, "\(body)")
}

/// No name where the store is not to a variable's first byte, where two
/// symbols share the word, or where the symbol is no variable.
@Test(arguments: ["_writeSecond", "_writeIndexed", "_writeAliased", "_writeLabelled", "_writeCustom"])
func aStoreThatIsNotToOneVariableKeepsItsAddressIfPresent(function: String) async throws {
    guard let bodies = try await globalDataBodies("libGlobalData.dylib") else { return }
    let body = try #require(bodies[function], "\(bodies.keys.sorted())")
    #expect(body.filter { $0.hasPrefix("mem64[0x") }.count == 1, "\(body)")
    #expect(!body.contains { $0.contains("&") }, "\(body)")
}

/// A bare page base is no variable's address: `adrp x1, page; b
/// usePage`, whose callee stores 16 bytes in, read `usePage(?,
/// &gCounter)` because gCounter starts the page.
@Test func aBarePageBaseIsNotAVariablesAddressIfPresent() async throws {
    guard let bodies = try await globalDataBodies("libGlobalData.dylib") else { return }
    let body = try #require(bodies["_passPage"], "\(bodies.keys.sorted())")
    #expect(body.filter { $0.hasPrefix("usePage(?, 0x") }.count == 1, "\(body)")
    #expect(!body.contains { $0.contains("&") }, "\(body)")
    // A store through the page is a write to gCounter, and the page
    // passed on is still only a page.
    let stored = try #require(bodies["_storeAndPassPage"], "\(bodies.keys.sorted())")
    #expect(stored.filter { $0.hasPrefix("mem64[&gCounter] = arg0") }.count == 1, "\(stored)")
    #expect(stored.filter { $0.contains("usePage(") && !$0.contains("&") }.count == 1, "\(stored)")
}

/// A load of the variable claims no value, and a const in `__TEXT` is
/// not named.
@Test(arguments: ["_readCounter", "_addressOfLimit"])
func aGlobalsContentsAndAConstAreNotNamedIfPresent(function: String) async throws {
    guard let bodies = try await globalDataBodies("libGlobalData.dylib") else { return }
    let body = try #require(bodies[function], "\(bodies.keys.sorted())")
    #expect(!body.contains { $0.contains("&") || $0.contains("gCounter") || $0.contains("kLimit") || $0.contains("7") }, "\(body)")
}

/// `strip -x` keeps the exported symbols and drops the static's.
@Test func aStrippedStaticKeepsItsAddressIfPresent() async throws {
    guard let bodies = try await globalDataBodies("libGlobalData.stripped.dylib") else { return }
    #expect(bodies["_writeCounter"]?.contains("mem64[&gCounter] = arg0") == true)
    let body = try #require(bodies["_bumpPrivate"])
    #expect(body.filter { $0.hasPrefix("mem64[0x") }.count == 1, "\(body)")
    #expect(!body.contains { $0.contains("&") }, "\(body)")
}

/// A Swift global is named by its declaration; the metadata and caches
/// beside it in `__data` are not variables.
@Test func aSwiftGlobalVariableIsNamedAndItsNeighboursAreNotIfPresent() async throws {
    guard let bodies = try await globalDataBodies("libGlobalDataSwift.dylib") else { return }
    let body = try #require(bodies["GlobalDataSwift.writeTotal(Swift.Int) -> ()"], "\(bodies.keys.sorted())")
    #expect(body.contains("mem64[&GlobalDataSwift.total] = arg0"), "\(body)")
    let named = bodies.values.joined().filter { $0.contains("&GlobalDataSwift") }
    #expect(named == ["mem64[&GlobalDataSwift.total] = arg0"], "\(named)")
}

@Test func onlyAVariablesSymbolNamesAVariable() {
    typealias Names = Disassembler.DataSymbolNames
    let variable: (String) -> String? = { _ in "Module.total : Swift.Int" }
    #expect(Names.variableName(of: "_gCounter", demangle: { _ in nil }) == "gCounter")
    #expect(Names.variableName(of: "_$s6Module5totalSivp", demangle: variable) == "Module.total")
    // A lazy cache's demangling also has " : "; only `…vp` is a variable.
    #expect(Names.variableName(of: "_$s6Module1SVAcA1PAAWL", demangle: { _ in "lazy cache for Module.S : Module.P" }) == nil)
    #expect(Names.variableName(of: "_$s6Module5totalSivp", demangle: { _ in nil }) == nil)
    #expect(Names.variableName(of: "_$s6Module5totalSivp", demangle: { _ in "no separator" }) == nil)
    for symbol in ["__dyld_private", "_readCounter.calls", "_OBJC_CLASS_$_Tally", "_", "gCounter", ""] {
        #expect(Names.variableName(of: symbol, demangle: { _ in nil }) == nil, "\(symbol)")
    }
}
