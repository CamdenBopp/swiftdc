import Foundation
import Testing
@testable import SwiftDecompilerCore

private let countedImages = [
    "libAsyncLoopCount.Onone", "libAsyncLoopCount.O",
    "libObjCAsyncCompletion.Onone", "libObjCAsyncCompletion.O", "libObjCAsyncCompletion.Osize",
    "libTypedAwaitEdge.Onone", "libTypedAwaitEdge.O",
].map { "Fixtures/Sample/\($0).dylib" }

/// The resume funclets the symbol table gives a function: the compiler
/// names each `<entry symbol>TQ<n>_` or `<entry symbol>TY<n>_`.
private func funcletSymbols(of entry: String, in functions: [DisassembledFunction]) -> Int {
    functions.count { function in
        guard function.symbol.hasPrefix(entry) else { return false }
        return function.symbol.dropFirst(entry.count)
            .wholeMatch(of: /T[QY][0-9]+_/) != nil
    }
}

/// A header that states a count states the symbol table's. The chain is
/// what the handoffs found, and `N resume funclet(s):` reads as the
/// function's total: asyncloopcount.swift's loop at -Onone read 1 over three.
@Test func aStatedResumeFuncletCountIsTheSymbolTablesIfPresent() async throws {
    var stated = 0
    var hedged = 0
    for path in countedImages {
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        for function in functions where function.asyncFunclet?.isEntry == true {
            guard let header = function.asyncHeaderLine(), let info = function.asyncFunclet else { continue }
            let recovered = info.chain.count - 1
            let symbols = funcletSymbols(of: function.symbol, in: functions)
            if header.contains("\(recovered) resume funclet(s):") {
                stated += 1
                #expect(recovered == symbols, "\(path): \(function.displayName): \(header)")
            } else if header.contains("recovered, more may exist") {
                hedged += 1
                #expect(recovered <= symbols, "\(path): \(function.displayName): \(header)")
            }
        }
    }
    guard FileManager.default.fileExists(atPath: countedImages[0]) else { return }
    #expect(stated > 0 && hedged > 0)
}

/// asyncloopcount.swift: at -Onone the loop's chain stops at its first
/// resume, two declared funclets have no parent, and no header of the image
/// states a total. At -O every funclet has a parent and both state three.
@Test func aChainThatStopsShortStatesNoTotalIfPresent() async throws {
    let short = "Fixtures/Sample/libAsyncLoopCount.Onone.dylib"
    let whole = "Fixtures/Sample/libAsyncLoopCount.O.dylib"
    guard FileManager.default.fileExists(atPath: short), FileManager.default.fileExists(atPath: whole) else { return }
    func headers(_ path: String) async throws -> [String: String] {
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        var result: [String: String] = [:]
        for function in functions where function.asyncFunclet?.isEntry == true {
            let name = String(function.displayName.prefix { $0 != "(" })
            result[name] = function.asyncHeaderLine()
            // The JSON says so of its chain, and only where it is proven.
            let values = try #require(JSONSerialization.jsonObject(with: Data([function].jsonString().utf8)) as? [[String: Any]])
            let json = try #require(values.first?["async"] as? [String: Any])
            #expect(json["chainIsWhole"] as? Bool == (path == whole ? true : nil), "\(path): \(name)")
        }
        return result
    }
    let unoptimized = try await headers(short)
    let loop = try #require(unoptimized["AsyncLoopCount.loopFetch"])
    #expect(loop.contains("resume funclet(s) recovered, more may exist: resume #1 @"), Comment(rawValue: loop))
    let one = try #require(unoptimized["AsyncLoopCount.oneFetch"])
    #expect(one.contains("recovered, more may exist"), Comment(rawValue: one))
    let optimized = try await headers(whole)
    for name in ["AsyncLoopCount.loopFetch", "AsyncLoopCount.oneFetch"] {
        let header = try #require(optimized[name])
        #expect(header.hasPrefix("// async function: 3 resume funclet(s): resume #1 @"), Comment(rawValue: header))
    }
}
