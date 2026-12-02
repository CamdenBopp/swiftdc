import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F08-b. A message that returns a struct of two doubles hands
/// back one member in d0 and the other in d1. The send was vetoed whole,
/// so `[self pointFrom:k].y` rendered `[self pointFrom:arg0]` and
/// `return ?`. objchfaresult.m states each body's behaviour.
private let images = ["libObjCHFAResult.O0.dylib", "libObjCHFAResult.O1.dylib"]

private func bodies(in image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    // Filtered: the whole-file array path names a local method symbol
    // `sub_…` (the open defect ObjCDirectTests notes).
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path, functionFilter: "[HR")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

@Test(arguments: images)
func aTwoDoubleMessageResultIsItsTwoMembersIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let expected = [
        "-[HRBox yOf:]": ["return [self pointFrom:arg0].x1"],
        "-[HRBox tripleX:]": ["return ([self pointFrom:arg0].x0 * 3.0)"],
        "-[HRBox sum:]": ["let r0 = [self pointFrom:arg0]", "return (r0.x0 + r0.x1)"],
        "-[HRBox peerSpread:]": ["let r0 = [self->_peer pointFrom:arg0]", "return (r0.x1 - r0.x0)"],
        // A tail send at -O1.
        "-[HRBox tailX:]": ["return [self pointFrom:(arg0 + 2)].x0"],
    ]
    for (name, lines) in expected {
        for body in try #require(bodies[name], "\(name)") {
            for line in lines { #expect(body.contains(line), "\(image) \(name):\n\(body)") }
        }
    }
}

@Test(arguments: images)
func aFloatingMessageResultOfAnotherShapeOrReceiverIsNotNamedIfPresent(image: String) async throws {
    guard let bodies = try await bodies(in: image) else { return }
    let controls = [
        ("-[HRBox anyY:at:]", "pointFrom:arg1]"), ("-[HRBox splitY:]", "[self splitFrom:arg0]"),
        ("-[HRBox smallY:]", "[self smallFrom:arg0]"), ("-[HRBox tripleZ:]", "[self tripleFrom:arg0]"),
        ("-[HRBox mixedD:]", "[self mixedFrom:arg0]"), ("-[HRBox forward:]", "[self pointFrom:(arg0 + 6)]"),
        ("-[HRSub inheritedY:]", "[self pointFrom:arg0]"),
    ]
    for (name, send) in controls {
        for body in try #require(bodies[name], "\(name)") {
            #expect(body.contains(send), "\(image) \(name):\n\(body)")
            #expect(!body.contains(".x0") && !body.contains(".x1") && !body.contains("let r0"),
                    "\(image) \(name):\n\(body)")
        }
    }
}

@Test func onlyAStructOfTwoDoubleMembersIsTwoDoubles() {
    #expect(ObjCArgumentABI.isTwoDoubles("{?=dd}"))
    #expect(ObjCArgumentABI.isTwoDoubles("{CGPoint=dd}"))
    for other in ["{?=ddd}", "{?=d}", "{?=dq}", "{?=qd}", "{?=ff}", "{?=qq}", "{?={?=dd}}", "d", "v"] {
        #expect(!ObjCArgumentABI.isTwoDoubles(other), "\(other)")
    }
}

/// Each v register promises its member's 64 bits and no more, and x0 is
/// no longer the receiver the call was given.
@Test func aTwoDoubleResultIsTwoSixtyFourBitMembers() throws {
    let words: [UInt32] = [0x9400_0002, 0xD65F_03C0, 0xD65F_03C0]
    let engine = try #require(CapstoneEngine())
    let bytes = words.flatMap { word in (0..<4).map { UInt8((word >> ($0 * 8)) & 0xff) } }
    let instructions = engine.disassemble(Data(bytes), address: 0).map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    let function = DisassembledFunction(symbol: "_f", demangledName: "f", startAddress: 0,
                                        instructions: Array(instructions.prefix(2)), source: .symbol)
    var tracer = ValueTracer()
    tracer.callReturnsTwoDoubles = { _, _ in true }
    let analysis = tracer.analyze(function, entry: .swiftFunction(scalarArguments: ["x0": 0]))
    #expect(analysis.exitFloatValues[4]
        == .unary(.floatResult(bits: 64, upperZero: true), .unary(.resultField("x0"), .callResult(0))))
    #expect(analysis.exitValues[4] == nil || analysis.exitValues[4] == .unknown)
}
