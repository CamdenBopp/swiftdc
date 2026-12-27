import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint G02-b. A generic function writes its result through x8
/// whatever the type is, and its printed result (`A`) says nothing of
/// the size, so a caller's read of the buffer was unknown: `copy(n) &+ 1`
/// rendered `copy<A>(local_28)` then `return ?`. The caller passes the
/// type's metadata; where that is a load of `type metadata for
/// Swift.Int`, the buffer is that call's Int. genericresult.swift states
/// what each function returns.
private func functions() async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/libGenericResult.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

/// The note a function with `count` unexplained stores opens with: the
/// -Onone copies above the buffer `copy` is given are not shown.
private func unshown(_ count: Int) -> String {
    "// \(count) stores not shown and not explained (see swiftdc audit)"
}

/// A function's structured body, one trimmed statement per element.
private func body(_ name: String, in functions: [DisassembledFunction]) throws -> [String] {
    let function = try #require(functions.first {
        $0.displayName.hasPrefix("GenericResult.\(name)(") || $0.displayName.hasPrefix("GenericResult.\(name)<")
    }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst()
        .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && $0 != "}" }
}

@Test func aGenericResultBoundToAWordIsThatCallsValueIfPresent() async throws {
    guard let functions = try await functions() else { return }
    // The argument is stored where `copy` is told to read it.
    #expect(try body("useInt", in: functions)
        == [unshown(2), "mem64[local_28] = arg0", "let r0 = GenericResult.copy<A>(local_28)", "return (r0 + 1)"])
    #expect(try body("useIntSink", in: functions)
        == [unshown(2), "mem64[local_28] = arg0", "let r0 = GenericResult.copy<A>(local_28)", "GenericResult.sink(r0)"])
    #expect(try body("useUnsigned", in: functions)
        == [unshown(2), "mem64[local_28] = arg0", "let r0 = GenericResult.copy<A>(local_28)", "return (r0 ^ 5)"])
    // The result is the second parameter, whose metadata is in x3.
    #expect(try body("useSecond", in: functions)
        == [unshown(4), "mem64[local_30] = arg0", "mem64[local_38] = arg1",
            "let r0 = GenericResult.second<A, B>(local_30, local_38)", "return (r0 - 2)"])
    // The inner result is copied to a local and passed on by address.
    #expect(try body("useTwice", in: functions).suffix(2)
        == ["let r0 = GenericResult.copy<A>(local_28)", "return (r0 + 6)"])
}

/// Each lacks one thing: genericresult.swift says which.
@Test func aGenericResultOfNoProvenSizeStaysUnknownIfPresent() async throws {
    guard let functions = try await functions() else { return }
    // The word after an Int's buffer is no part of the result.
    #expect(try body("keepsNeighbour", in: functions)
        == ["mem64[local_20] = arg0", "GenericResult.copy<A>(local_20)", "return ?"])
    for name in ["useTrio", "useString", "useMarked", "useUnboxed", "useOwn"] {
        let lines = try body(name, in: functions)
        #expect(lines.last == "return ?", "\(name): \(lines)")
        #expect(!lines.contains { $0.hasPrefix("let r0") }, "\(name): \(lines)")
    }
    #expect(try body("useByte", in: functions)
        == [unshown(2), "mem8[local_1a] = (arg0 & 255)", "GenericResult.copy<A>(local_1a)", "GenericResult.sinkByte(?)"])
}

/// Which register carries a parameter's metadata, from the printed name
/// of a callee with no requirement.
@Test func metadataRegistersOfAnUnconstrainedCallee() {
    func registers(_ callee: String) -> [String: String] {
        Disassembler.unconstrainedGenericMetadataRegisters(
            callee: callee, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(), fieldMaps: [:])
    }
    #expect(registers("M.copy<A>(A) -> A") == ["x1": "A"])
    #expect(registers("M.second<A, B>(A, B) -> B") == ["x2": "A", "x3": "B"])
    // A scalar formal takes its own register; a Double takes none of these.
    #expect(registers("M.f<A>(Swift.Int, A) -> A") == ["x2": "A"])
    #expect(registers("M.f<A>(Swift.Double, A) -> A") == ["x1": "A"])
    // A requirement, or a formal that can supply the parameter.
    #expect(registers("M.f<A where A: M.P>(A) -> A").isEmpty)
    #expect(registers("M.f<A>(M.Box<A>) -> A").isEmpty)
    #expect(registers("M.f<A>(Swift.Array<A>) -> A").isEmpty)
    // Not generic, a method, a specialization.
    #expect(registers("M.f(Swift.Int) -> Swift.Int").isEmpty)
    #expect(registers("M.T.f<A>(A) -> A").isEmpty)
    #expect(registers("generic specialization <Swift.Int> of M.copy<A>(A) -> A").isEmpty)
}
