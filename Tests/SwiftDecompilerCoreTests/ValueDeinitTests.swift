import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A noncopyable struct's `deinit` and a class's destroying destructor
/// print the same bare `T.deinit`. Only the class's returns its receiver.
/// Read by the name alone, `deinit { _ = bump() }` of a struct rendered
/// `return bump()`, a value the function does not return.
/// valuedeinit.swift states what each one does.
@Test func aStructsDeinitReturnsNothingIfPresent() async throws {
    let path = "Fixtures/Sample/libValueDeinit.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    func body(_ name: String) throws -> String {
        let function = try #require(functions.first { $0.displayName == "ValueDeinit.\(name).deinit" }, "\(name)")
        return function.renderStructured() + "\n" + function.renderPseudo()
    }
    for name in ["Small", "Wide"] {
        let text = try body(name)
        #expect(text.contains("ValueDeinit.bump()"), Comment(rawValue: text))
        #expect(!text.contains("return ValueDeinit.bump()") && !text.contains("return self"), Comment(rawValue: text))
    }
    // The class's destroying destructor still hands its object back.
    #expect(try body("Held").contains("return self"))
}

@Test func onlyAClassSymbolIsADestroyingDestructor() {
    #expect(Disassembler.destroyingDeinitResult(symbol: "_$s1M4HeldCfd", displayName: "M.Held.deinit") == .integer)
    #expect(Disassembler.destroyingDeinitResult(symbol: "_$s1M5SmallVfD", displayName: "M.Small.deinit") == nil)
    #expect(Disassembler.destroyingDeinitResult(symbol: "_$s1M4FlagOfD", displayName: "M.Flag.deinit") == nil)
    #expect(Disassembler.destroyingDeinitResult(symbol: "_$s1M4HeldCfD", displayName: "M.Held.__deallocating_deinit") == nil)
}

/// At a call, the callee's printed name is the same too. A call proven to
/// reach a class's destructor hands x20 back in x0; any other call named
/// `T.deinit` leaves an ordinary result.
@Test func onlyACallToAClassDeinitReturnsItsReceiver() throws {
    // mov x20, x0; bl +8; ret; ret
    let words: [UInt32] = [0xAA00_03F4, 0x9400_0002, 0xD65F_03C0, 0xD65F_03C0]
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
    let instructions = engine.disassemble(Data(bytes), address: 0).prefix(3).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail,
                    callee: .kept($0.controlFlow == .call ? "M.Thing.deinit" : nil))
    }
    let function = DisassembledFunction(symbol: "_f", demangledName: "f", startAddress: 0,
                                        instructions: Array(instructions), source: .symbol)
    var tracer = ValueTracer()
    tracer.classDeinitCallSites = [4]
    #expect(tracer.analyze(function, entry: .swiftFunction(scalarArguments: ["x0": 0])).exitValues[8] == .argument(0))
    tracer.classDeinitCallSites = []
    #expect(tracer.analyze(function, entry: .swiftFunction(scalarArguments: ["x0": 0])).exitValues[8] != .argument(0))
}

@Test func aDeinitCallIsAClassDestructorByItsSymbolOrItsOwnerIfPresent() throws {
    let empty = ClassTypeIndex()
    // An import says which by its symbol.
    #expect(Disassembler.reachesClassDeinit(callee: "K.Held.deinit", importedSymbol: "_$s1K4HeldCfd", classTypeIndex: empty))
    #expect(!Disassembler.reachesClassDeinit(callee: "K.Small.deinit", importedSymbol: "_$s1K5SmallVfD", classTypeIndex: empty))
    // A callee of the image is a class's only where the image's own
    // metadata says its owner is a class.
    #expect(!Disassembler.reachesClassDeinit(callee: "K.Small.deinit", importedSymbol: nil, classTypeIndex: empty))
    let path = "Fixtures/Sample/libValueDeinit.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let index = ClassTypeIndex.build(in: try BinaryLoader.load(path: path))
    #expect(Disassembler.reachesClassDeinit(callee: "ValueDeinit.Held.deinit", importedSymbol: nil, classTypeIndex: index))
    #expect(!Disassembler.reachesClassDeinit(callee: "ValueDeinit.Small.deinit", importedSymbol: nil, classTypeIndex: index))
}
