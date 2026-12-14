import Demangling
import Foundation
import MachOKit
import SwiftLayout
import Testing
@testable import SwiftDecompilerCore

/// Sprint E04-a. Beside a result too large for registers a typed error
/// cannot share them: the caller passes a buffer for it in the general
/// register after the formals, and a throw stores the error's tag
/// through it. That register was unseeded, so `one(_ k: Int)
/// throws(Fault) -> Big` rendered `mem8[x19] = 2` and then `throw ?`.
/// typederrorbuffer.swift and typederrorbuffer.s state what each throws.
private let images = ["libTypedErrorBuffer.dylib", "libTypedErrorBuffer.opt.dylib", "libTypedErrorBuffer.size.dylib"]

@Test(arguments: images)
func aTagStoredThroughTheErrorBufferNamesTheThrowIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func thrown(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("TypedErrorBuffer.\(name)(") }, "\(name) in \(image)")
        return function.renderStructured().components(separatedBy: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { $0.hasPrefix("throw ") }
    }
    // The buffer in x1, behind two formals in x2, and in x0 with none.
    #expect(try thrown("one") == ["throw TypedErrorBuffer.Fault.high"])
    #expect(try thrown("behindTwo") == ["throw TypedErrorBuffer.Fault.mid"])
    #expect(try thrown("none") == ["throw TypedErrorBuffer.Fault.low"])
    // A float formal takes no general register: the buffer is x1.
    #expect(try thrown("afterFloat") == ["throw TypedErrorBuffer.Fault.high"])
    // A direct result: the error is in x0, as before.
    #expect(try thrown("small") == ["throw TypedErrorBuffer.Fault.mid"])
    // Two throws whose stores share a block, a call after the store,
    // another store after it, a store of four bytes, one a byte past the
    // buffer's start, and one at an index register from it.
    for name in ["two", "storeThenCall", "storeThenStore", "wordStore", "offsetStore", "indexStore"] {
        let lines = try thrown(name)
        #expect(!lines.isEmpty && lines.allSatisfy { $0 == "throw ?" }, "\(image) \(name): \(lines)")
    }
}

/// Which register the buffer is in, from the symbol, the entry's formals
/// and the result's layout.
@Test func theErrorBufferFollowsTheGeneralFormalsOfAnIndirectResult() {
    let word = StaticTypeLayout(size: 8, stride: 8, alignmentMask: 7, extraInhabitantCount: 0, isBitwiseTakable: true)
    func big(_ count: Int) -> FieldMap {
        let fields = ["a", "b", "c", "d", "e"].prefix(count).enumerated().map { index, name in
            FieldLayoutEntry(fieldName: name, offset: index * 8, typeMangledName: "s6UInt64V", layout: word, resolution: .computed)
        }
        var map = FieldMap(typeName: "Big", layout: AggregateFieldLayout(
            fields: fields, size: count * 8, stride: count * 8, alignment: 8, extraInhabitantCount: 0))
        map.isStruct = true
        map.isGeneric = false
        return map
    }
    let fault = "TypedErrorBuffer.Fault"
    let names = [
        "_$s16TypedErrorBuffer3oneyAA3BigVSiAA5FaultOYKF":
            "TypedErrorBuffer.one(Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big",
        "_$s16TypedErrorBuffer9behindTwoyAA3BigVSi_SitAA5FaultOYKF":
            "TypedErrorBuffer.behindTwo(Swift.Int, Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big",
        "_$s16TypedErrorBuffer4noneAA3BigVyAA5FaultOYKF":
            "TypedErrorBuffer.none() throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big",
        "_$s16TypedErrorBuffer10afterFloatyAA3BigVSd_SitAA5FaultOYKF":
            "TypedErrorBuffer.afterFloat(Swift.Double, Swift.Int) throws(TypedErrorBuffer.Fault) -> TypedErrorBuffer.Big",
        "_$s16TypedErrorBuffer5smallys6UInt64VSiAA5FaultOYKF":
            "TypedErrorBuffer.small(Swift.Int) throws(TypedErrorBuffer.Fault) -> Swift.UInt64",
    ]
    let cases = EnumCaseIndex(byQualifiedName: [fault: ["low", "mid", "high"]])
    func register(_ symbol: String, entry: MethodEntryConvention?, fields: Int = 5,
                  cases: EnumCaseIndex = cases) -> Int? {
        let function = DisassembledFunction(symbol: symbol, demangledName: names[symbol], startAddress: 0x1000,
                                            instructions: [], source: .symbol)
        return Disassembler.typedErrorBufferRegister(
            of: function, entry: entry, fieldMaps: ["TypedErrorBuffer.Big": big(fields)], enumCaseIndex: cases)
    }
    let one = "_$s16TypedErrorBuffer3oneyAA3BigVSiAA5FaultOYKF"
    let two = "_$s16TypedErrorBuffer9behindTwoyAA3BigVSi_SitAA5FaultOYKF"
    #expect(register(one, entry: .swiftFunction(scalarArguments: ["x0": 0])) == 1)
    #expect(register(two, entry: .swiftFunction(scalarArguments: ["x0": 0, "x1": 1])) == 2)
    #expect(register("_$s16TypedErrorBuffer4noneAA3BigVyAA5FaultOYKF", entry: nil) == 0)
    // A float formal is no general register.
    #expect(register("_$s16TypedErrorBuffer10afterFloatyAA3BigVSd_SitAA5FaultOYKF",
                     entry: .swiftFunction(scalarArguments: ["v0": 0, "x0": 1])) == 1)
    // A result that fits registers has no buffer, and neither has one
    // whose error is not a no-payload enum of this image.
    #expect(register(one, entry: .swiftFunction(scalarArguments: ["x0": 0]), fields: 4) == nil)
    #expect(register("_$s16TypedErrorBuffer5smallys6UInt64VSiAA5FaultOYKF", entry: .swiftFunction(scalarArguments: ["x0": 0])) == nil)
    #expect(register(one, entry: .swiftFunction(scalarArguments: ["x0": 0]), cases: EnumCaseIndex()) == nil)
    // A formal that is not placed, one that is more than its register,
    // and a convention with a receiver.
    #expect(register(two, entry: .swiftFunction(scalarArguments: ["x0": 0])) == nil)
    #expect(register(two, entry: .swiftFunction(scalarArguments: ["x0": 0, "x2": 1])) == nil)
    #expect(register(one, entry: .swiftFunction(scalarArguments: ["x0": 0], argumentFields: ["x1": [0, 8]])) == nil)
    #expect(register(one, entry: .swiftInstance(scalarArguments: ["x0": 0])) == nil)
    #expect(register(one, entry: nil) == nil)
}

/// The seeded register is the buffer, through a callee-saved copy.
@Test func theEntrySeedsItsErrorBufferRegister() throws {
    let engine = try #require(CapstoneEngine())
    // mov x19, x1; mov x0, x19; ret
    let words: [UInt32] = [0xaa0103f3, 0xaa1303e0, 0xd65f03c0]
    let bytes = Data(words.flatMap { word in (0 ..< 4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let instructions = engine.disassemble(bytes, address: 0x1000).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail, callee: .kept(nil))
    }
    let function = DisassembledFunction(symbol: "f", demangledName: nil, startAddress: 0x1000,
                                        instructions: instructions, source: .address)
    var tracer = ValueTracer()
    #expect(tracer.analyze(function, entry: nil).exitValues[0x1008] != .typedErrorBuffer)
    tracer.typedErrorBufferRegister = 1
    #expect(tracer.analyze(function, entry: nil).exitValues[0x1008] == .typedErrorBuffer)
    tracer.typedErrorBufferRegister = 2
    #expect(tracer.analyze(function, entry: nil).exitValues[0x1008] != .typedErrorBuffer)
}
