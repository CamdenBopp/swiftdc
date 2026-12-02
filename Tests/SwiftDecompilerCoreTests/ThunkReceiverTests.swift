import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A dispatch thunk is entered with `self` in x20, and a caller that set
/// x20 before an earlier call does not set it again. Only an x20 written
/// for the call itself was read, so `sink(n); x.hashValue` rendered
/// `hashValue.getter()`, a getter with no receiver. thunkreceiver.swift
/// states each body's behaviour.
private let images = ["libThunkReceiver.dylib", "libThunkReceiver.opt.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    var bodies: [String: [String]] = [:]
    for function in functions where function.displayName.hasPrefix("ThunkReceiver.") {
        let name = function.displayName.dropFirst("ThunkReceiver.".count).prefix { $0 != "(" && $0 != "<" }
        bodies[String(name)] = [function.renderStructured(), function.renderPseudo()]
    }
    return bodies
}

@Test(arguments: images)
func aDispatchThunkKeepsTheReceiverSetBeforeAnEarlierCallIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let getter = "dispatch thunk of Swift.Hashable.hashValue.getter"
    for body in try #require(bodies["after"]) {
        #expect(body.contains("\(getter)(self: arg0) + r0)"), "\(image):\n\(body)")
    }
    for body in try #require(bodies["twice"]) {
        #expect(body.components(separatedBy: "\(getter)(self: arg0)").count == 3, "\(image):\n\(body)")
    }
    for body in try #require(bodies["both"]) {
        #expect(body.contains("\(getter)(self: arg0)") && body.contains("\(getter)(self: arg1)"), "\(image):\n\(body)")
    }
    // A static requirement's x20 is the Self metatype, for both calls.
    for body in try #require(bodies["differ"]) {
        #expect(body.components(separatedBy: "== infix(self: type metadata for A, ").count == 3, "\(image):\n\(body)")
    }
    // No body renders a thunk call without a receiver.
    for (name, renders) in bodies {
        for body in renders {
            #expect(!body.contains("getter()") && !body.contains("makeIterator()") && !body.contains("next()"),
                    "\(image) \(name):\n\(body)")
        }
    }
}

/// A receiver that is no named value is still a receiver: the call
/// shows the slot, unknown, never a call that takes none.
@Test(arguments: images)
func aDispatchThunkWithAnUnnamedReceiverShowsTheSlotIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["count"]) {
        #expect(body.contains("dispatch thunk of Swift.Sequence.makeIterator(self: "), "\(image):\n\(body)")
        #expect(body.contains("dispatch thunk of Swift.IteratorProtocol.next(self: "), "\(image):\n\(body)")
    }
    // An x20 this analysis does not follow is still a receiver.
    for body in try #require(bodies["sumAny"]) {
        #expect(body.contains("dispatch thunk of Swift.Sequence.makeIterator(self: "), "\(image):\n\(body)")
        #expect(body.contains("dispatch thunk of Swift.IteratorProtocol.next(self: "), "\(image):\n\(body)")
    }
    // A function that is no thunk keeps the rule it had: sink takes none.
    for body in try #require(bodies["after"]) {
        #expect(body.contains("ThunkReceiver.sink(arg1)") || body.contains("ThunkReceiver.sink("), "\(image):\n\(body)")
        #expect(!body.contains("sink(self:"), "\(image):\n\(body)")
    }
}

/// The rule is a dispatch thunk's alone. Any other callee keeps the
/// freshness rule: a one-word struct's getter takes `self` in x0, and an
/// x20 left over from an earlier call is the caller's own.
@Test func aCalleeThatIsNoThunkTakesNoStaleReceiverIfPresent() async throws {
    // `_main` reads `ABIOneWord.a.getter(abiMakeOne(10))` after other calls.
    let path = "Fixtures/Sample/abi-source-resilient-oracle"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "main")
    }
    let renders = functions.map { $0.renderStructured() }
    #expect(renders.contains { $0.contains("ABIOneWord.a.getter(") })
    #expect(!renders.contains { $0.contains("ABIOneWord.a.getter(self: ") })
}

/// A stack buffer that is sized at run time (`sub x22, x9, x8; mov sp,
/// x22` after the stack probe) is named by a number in the function, in
/// registers and in the frame words that unoptimized code spills it to.
/// The iterator's buffer was `self: ?` for `makeIterator` and `next`.
@Test(arguments: images)
func aReceiverInARunTimeSizedBufferIsNamedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    for body in try #require(bodies["count"]) {
        func buffer(after prefix: String) throws -> Substring {
            let start = try #require(body.range(of: prefix + "buffer"), "\(prefix)\n\(body)").upperBound
            return body[start...].prefix { $0.isNumber }
        }
        // The sequence is copied into one buffer, and that copy is the
        // receiver of makeIterator.
        let copied = try buffer(after: "initializeWithCopy value witness for A(")
        #expect(try buffer(after: "makeIterator(self: ") == copied, "\(image):\n\(body)")
        // The iterator is another buffer: the receiver of next, destroyed
        // at the end.
        let iterator = try buffer(after: "next(self: ")
        #expect(iterator != copied && !iterator.isEmpty, "\(image):\n\(body)")
        #expect(try buffer(after: "destroy value witness for A.Iterator(") == iterator, "\(image):\n\(body)")
        #expect(!body.contains("self: ?"), "\(image):\n\(body)")
    }
    // A function that makes no such allocation names no buffer.
    for name in ["after", "twice", "both", "differ", "sink"] {
        for body in try #require(bodies[name]) { #expect(!body.contains("buffer"), "\(name):\n\(body)") }
    }
}

/// Size-optimized code sets x20 in an outlined helper, which this
/// analysis does not follow. A thunk call with an unknown x20 still shows
/// its receiver, unknown: `bl thunk; ret` in a function that never wrote
/// x20 reads `f(self: ?)`, never `f()`.
@Test func aDispatchThunkWithAnUnknownX20StillHasAReceiver() async throws {
    let file = FileManager.default.temporaryDirectory.appendingPathComponent("thunk-receiver-\(UUID().uuidString).o")
    let header: [UInt32] = [0xfeedfacf, 0x0100000c, 0, 1, 0, 0, 0, 0]
    var data = Data(header.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    data.append(Data(count: 1024 - data.count))
    try data.write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let function = try await withStableDependencies {
        let machO = try BinaryLoader.load(path: file.path)
        let resolver = Disassembler.ReferenceResolver(names: [:], stringRanges: [], machO: machO, demangleSymbol: { _ in nil })
        let context = Disassembler.PerFunctionContext(resolver: resolver, swiftTargets: [0x2000],
            objcIndex: ObjCMetadataIndex(methods: [:], fieldMaps: [:]),
            fieldMaps: [:], selfIndex: SelfTypeIndex(bindings: [:]), vtableIndex: VTableIndex(),
            enumCaseIndex: EnumCaseIndex(), payloadEnumIndex: PayloadEnumCaseIndex(), classTypeIndex: ClassTypeIndex(),
            classParameterFields: ClassParameterFieldIndex(), asyncIndex: .empty, asyncChainSlots: [:])
        // bl 0x2000; ret
        let words: [UInt32] = [0x94000400, 0xd65f03c0]
        let code = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let engine = try #require(CapstoneEngine())
        let instructions = engine.disassemble(code, address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                branchTarget: $0.branchTarget, detail: $0.detail,
                callee: .kept($0.controlFlow == .call ? "dispatch thunk of M.P.f() -> Swift.Int" : nil))
        }
        let raw = DisassembledFunction(symbol: "_caller", demangledName: nil, startAddress: 0x1000,
                                       instructions: instructions, source: .symbol)
        return Disassembler(preset: .default).analyzeFunction(raw, context: context)
    }
    for output in [function.renderStructured(), function.renderPseudo()] {
        #expect(output.contains("M.P.f(self: ?)"), Comment(rawValue: output))
    }
}
