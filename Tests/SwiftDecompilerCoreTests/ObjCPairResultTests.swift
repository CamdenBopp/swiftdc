import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F08-a. A message that returns a struct of two 64-bit integers
/// hands back one member in x0 and the other in x1. The send's x0 was
/// vetoed as "may be an aggregate" and x1 was unknown, so `[self
/// pairFrom:x].b - 5` rendered `[self pairFrom:arg0]` and `return ?`.
/// objcpairresult.m states each body's behaviour.
private let images = ["libObjCPairResult.O0.dylib", "libObjCPairResult.O1.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    // Filtered: the whole-file array path names a local method symbol
    // `sub_…` (the open defect ObjCDirectTests notes).
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[PR")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

@Test(arguments: images)
func aTwoWordMessageResultIsItsTwoMembersIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let expected = [
        "-[PRBox second:]": ["return ([self pairFrom:arg0].x1 - 5)"],
        "-[PRBox first:]": ["return ([self pairFrom:arg0].x0 ^ 3)"],
        "-[PRBox sum:]": ["let r0 = [self pairFrom:arg0]", "return (r0.x0 + r0.x1)"],
        "-[PRBox peerSpread:]": ["let r0 = [self->_peer pairFrom:arg0]", "return (r0.x1 - r0.x0)"],
        "-[PRBox wideHigh:]": ["return ([self wideFrom:arg0].x1 + 11)"],
        // A tail send at -O1.
        "-[PRBox tailFirst:]": ["return [self pairFrom:(arg0 + 2)].x0"],
        // Two doubles are d0 and d1 (sprint F08-b).
        "-[PRBox pointY:]": ["return [self pointFrom:arg0].x1"],
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(body.contains(line), "\(image) \(name):\n\(body)") }
        }
    }
}

@Test(arguments: images)
func aMessageResultOfAnotherShapeOrReceiverIsNotNamedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let controls = [
        ("-[PRBox anySecond:at:]", "pairFrom:arg1]"), ("-[PRBox splitSecond:]", "[self splitFrom:arg0]"),
        ("-[PRBox tripleThird:]", "[self tripleFrom:arg0]"), ("-[PRBox mixedCount:]", "[self mixedFrom:arg0]"),
        ("-[PRBox halvesHigh:]", "[self halvesFrom:arg0]"), ("-[PRBox nestedSecond:]", "[self nestedFrom:arg0]"),
        ("-[PRBox taggedCount:]", "[self taggedFrom:arg0]"),
        ("-[PRSub inheritedSecond:]", "[self pairFrom:arg0]"),
        // The whole pair handed on is neither member: it is the send
        // (sprint F08-e, ObjCPairForwardTests).
        ("-[PRBox forward:]", "return [self pairFrom:(arg0 + 6)]"),
    ]
    for (name, send) in controls {
        for body in try #require(bodies[name], "\(name)") {
            #expect(body.contains(send), "\(image) \(name):\n\(body)")
            #expect(!body.contains(".x0") && !body.contains(".x1") && !body.contains("let r0"),
                    "\(image) \(name):\n\(body)")
        }
    }
}

@Test func onlyAStructOfTwoIntegerMembersIsTwoIntegerWords() {
    #expect(ObjCArgumentABI.isTwoIntegerWords("{?=qq}"))
    #expect(ObjCArgumentABI.isTwoIntegerWords("{PRWide=Qq}"))
    for other in ["{?=qqq}", "{?=q}", "{?=qd}", "{?=ii}", "{?=q^v}", "{?={?=qq}}", "{?=\"a\"q\"b\"q}", "q", "v"] {
        #expect(!ObjCArgumentABI.isTwoIntegerWords(other), "\(other)")
    }
}

/// v0 is no part of two integer words, and the callee may leave anything
/// there: `fmov d0, #2.5; bl; ret` must not return the 2.5 set before
/// the call.
@Test func aTwoWordResultLeavesNothingInV0() throws {
    let words: [UInt32] = [0x1E60_9000, 0x9400_0002, 0xD65F_03C0, 0xD65F_03C0]
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
    let instructions = engine.disassemble(Data(bytes), address: 0).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    #expect(instructions.first?.text.contains("fmov") == true && instructions.count == 4)
    let function = DisassembledFunction(symbol: "_f", demangledName: "f", startAddress: 0,
                                        instructions: Array(instructions.prefix(3)), source: .symbol)
    var tracer = ValueTracer()
    let before = tracer.analyze(function, entry: .swiftFunction(scalarArguments: [:]))
    tracer.callReturnsTwoIntegerWords = { _, _ in true }
    let after = tracer.analyze(function, entry: .swiftFunction(scalarArguments: [:]))
    #expect(after.exitFloatValues[8] == nil || after.exitFloatValues[8] == .unknown)
    #expect(after.exitValues[8] == .unary(.resultField("x0"), .callResult(4)))
    #expect(before.exitValues[8] == .callResult(4))
}
