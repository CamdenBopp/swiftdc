import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C03-c. LLVM's function merging keeps one body for closures that
/// differ only in a constant and appends a parameter for it. The merged
/// body read that word unseeded: `merged closure #1 (Int, Int) -> Int`
/// rendered `mix(arg0, ?)` for `mix(a, 1001)` and its siblings, while the
/// thunks beside it showed the call `merged closure #1 (arg0, arg1, 1001)`.
/// mergedclosure.swift states each closure's true behaviour.
private let optimized = ["libMergedClosure.opt.dylib", "libMergedClosure.size.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

private func body(_ function: DisassembledFunction) -> String {
    function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

private func merged(_ signature: String, in functions: [DisassembledFunction]) throws -> String {
    body(try #require(functions.first { $0.displayName.hasPrefix("merged closure #1 \(signature) -> Swift.Int in ") }, "\(signature)"))
}

/// The appended constant is the word after the formals, named by position
/// as the thunk's call passes it. No original's constant and no capture
/// name is put on it.
@Test func aMergedClosureReadsItsAppendedConstantIfPresent() async throws {
    guard let functions = try await functions(in: "libMergedClosure.opt.dylib") else { return }
    #expect(try merged("(Swift.Int, Swift.Int)", in: functions) == """
        let r0 = MergedClosure.mix(arg0, arg2)
        let r1 = MergedClosure.mix(r0, MergedClosure.mix(arg1, arg0))
        return (MergedClosure.mix(arg1, 7) + r1)
        """)
    let thunk = try #require(functions.first { $0.displayName.hasPrefix("closure #1 (Swift.Int, Swift.Int) -> Swift.Int in MergedClosure.second()") })
    // second()'s closure branches to the body merged under first()'s name;
    // the owner keeps it from reading as a call to itself.
    #expect(body(thunk) == "merged closure #1 in MergedClosure.first()(arg0, arg1, 2002)\nreturn ?")
}

/// With no formals the constant is the only input. A float formal takes no
/// general register, so beside `(Double, Int)` the constant is x1 and the
/// third input.
@Test(arguments: optimized)
func aMergedClosuresInputIsPlacedOnlyAfterGeneralFormalsIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    #expect(try merged("()", in: functions) == """
        let r0 = MergedClosure.mix(MergedClosure.mix(arg0, 3), 9)
        return (MergedClosure.mix(arg0, 4) + r0)
        """)
    #expect(try merged("(Swift.Double, Swift.Int)", in: functions) == """
        let r0 = MergedClosure.blend(arg0, arg2)
        let r1 = MergedClosure.blend(arg0, arg1)
        return ((r1 + r0) + MergedClosure.mix(arg1, 5))
        """)
}

/// Unoptimized, nothing is merged: each closure keeps its own constant.
@Test func nothingIsMergedUnoptimizedIfPresent() async throws {
    guard let functions = try await functions(in: "libMergedClosure.dylib") else { return }
    #expect(!functions.contains { $0.displayName.hasPrefix("merged ") })
    let second = try #require(functions.first { $0.displayName.hasPrefix("closure #1 (Swift.Int, Swift.Int) -> Swift.Int in MergedClosure.second()") })
    #expect(body(second).contains("MergedClosure.mix(arg0, 2002)"), "\(body(second))")
}

/// The convention itself: only a `merged` name, only past formals that are
/// each one general register in order, and only as far as the body proves.
@Test func aMergedEntryAppendsOnlyBodyProvenWords() {
    let two = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0, "x1": 1])
    let three = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0, "x1": 1, "x2": 2])
    func entry(_ ordinary: MethodEntryConvention?, name: String = "merged closure #1 (Swift.Int, Swift.Int) -> Swift.Int in M.f()",
               formals: Int? = 2, proven: Int = 3) -> MethodEntryConvention? {
        Disassembler.mergedInputEntry(ordinary, name: name, formals: formals, provenArgumentCount: proven)
    }
    #expect(entry(two) == three)
    #expect(entry(two, proven: 8) == .swiftFunction(scalarArguments: Dictionary(uniqueKeysWithValues: (0 ..< 8).map { ("x\($0)", $0) })))
    // Not merged, no parsed signature, nothing more proven, more than the
    // registers there are.
    #expect(entry(two, name: "closure #1 (Swift.Int, Swift.Int) -> Swift.Int in M.f()") == two)
    #expect(entry(two, formals: nil) == two)
    #expect(entry(two, proven: 2) == two)
    #expect(entry(two, proven: 9) == two)
    // An async body: x0 of a resume funclet is the awaited result.
    #expect(Disassembler.mergedInputEntry(two, name: "merged f(Swift.Int, Swift.Int) async -> ()", formals: 2,
                                          provenArgumentCount: 3, isAsync: true) == two)
    #expect(Disassembler.mergedInputEntry(nil, name: "merged f() async -> ()", formals: 0,
                                          provenArgumentCount: 1, isAsync: true) == nil)
    // No formals: the appended words are all there is. Nothing proven
    // leaves it without a convention.
    #expect(entry(nil, formals: 0, proven: 1) == .swiftFunction(scalarArguments: ["x0": 0]))
    #expect(entry(nil, formals: 0, proven: 0) == nil)
    #expect(entry(nil) == nil)
    // A formal that is not placed, or not in a general register.
    let partial = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0])
    #expect(entry(partial) == partial)
    // A float formal: the word follows the general formals, but only where
    // the body can read no v register past the formals' own.
    let mixed = MethodEntryConvention.swiftFunction(scalarArguments: ["v0": 0, "x0": 1])
    func float(_ ordinary: MethodEntryConvention, proven: Int, mask: UInt8) -> MethodEntryConvention? {
        Disassembler.mergedInputEntry(ordinary, name: "merged closure #1 (Swift.Double, Swift.Int) -> Swift.Int in M.f()",
                                      formals: 2, provenArgumentCount: proven, mayReadFloatArguments: mask)
    }
    #expect(float(mixed, proven: 2, mask: 0b1) == .swiftFunction(scalarArguments: ["v0": 0, "x0": 1, "x1": 2]))
    #expect(float(mixed, proven: 3, mask: 0) == .swiftFunction(scalarArguments: ["v0": 0, "x0": 1, "x1": 2, "x2": 3]))
    #expect(float(mixed, proven: 2, mask: 0b11) == mixed)
    #expect(float(mixed, proven: 1, mask: 0b1) == mixed)
    #expect(entry(mixed) == mixed)
    // A bank not filled in order, a formal placed twice, an index that is no formal's.
    let gapFloat = MethodEntryConvention.swiftFunction(scalarArguments: ["v1": 0, "x0": 1])
    #expect(float(gapFloat, proven: 2, mask: 0) == gapFloat)
    let gapGeneral = MethodEntryConvention.swiftFunction(scalarArguments: ["x1": 0, "v0": 1])
    #expect(float(gapGeneral, proven: 3, mask: 0b1) == gapGeneral)
    let twice = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0, "x1": 1, "x2": 1])
    #expect(entry(twice, proven: 4) == twice)
    let stray = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0, "x1": 5])
    #expect(entry(stray, proven: 3) == stray)
    // Metadata, witness tables, existential tables, struct fields.
    for other in [
        MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0, "x1": 1], genericMetadata: ["x2": "T"]),
        .swiftFunction(scalarArguments: ["x0": 0, "x1": 1], genericWitnessTables: ["x2": 0]),
        .swiftFunction(scalarArguments: ["x0": 0, "x1": 1], existentialTables: ["x2": 0]),
        .swiftFunction(scalarArguments: ["x0": 0, "x1": 1], argumentFields: ["x2": [1, 8]]),
        .swiftInstance(scalarArguments: ["x0": 0, "x1": 1]),
    ] {
        #expect(entry(other) == other)
    }
}

/// A merged partial-apply forwarder is still entered with the closure's
/// context in x20: each original moves its constant into place and
/// branches. Its capture read `mix(arg1, ?)` for `mix(b, k)`.
@Test func aMergedForwarderReadsItsCaptureFromItsContextIfPresent() async throws {
    guard let functions = try await functions(in: "libMergedClosure.opt.dylib") else { return }
    let forwarder = try #require(functions.first { $0.displayName.hasPrefix("merged partial apply forwarder for closure #1 ") })
    #expect(body(forwarder) == """
        let r0 = MergedClosure.mix(arg0, arg2)
        let r1 = MergedClosure.mix(r0, MergedClosure.mix(arg1, context[0x10]))
        return (MergedClosure.mix(arg1, 7) + r1)
        """)
    #expect(Disassembler.isPartialApplyForwarderName("partial apply forwarder for closure #1 () -> () in M.f()"))
    #expect(Disassembler.isPartialApplyForwarderName("merged partial apply forwarder for closure #1 () -> () in M.f()"))
    #expect(!Disassembler.isPartialApplyForwarderName("merged closure #1 () -> () in M.f()"))
    #expect(!Disassembler.isPartialApplyForwarderName("closure #1 () -> () in M.partial apply forwarder for ()"))
}

/// mergedfloatconst.swift at -O: the two closures differ in a Double and
/// an Int constant, so the merged body takes d1 and x1 after its formals
/// and nothing says which was appended first. Both stay unknown.
@Test func anAppendedFloatConstantLeavesTheAppendedWordUnnamedIfPresent() async throws {
    let path = "Fixtures/Sample/libMergedFloatConst.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let body = try #require(functions.first {
        $0.displayName.hasPrefix("merged closure #1 (Swift.Double, Swift.Int)")
    }).renderStructured()
    #expect(body.contains("MergedFloatConst.mixf(arg0, ?, arg1)"), Comment(rawValue: body))
    #expect(body.contains("MergedFloatConst.blend(arg0, ?)"), Comment(rawValue: body))
    #expect(!body.contains("arg2"), Comment(rawValue: body))
}
