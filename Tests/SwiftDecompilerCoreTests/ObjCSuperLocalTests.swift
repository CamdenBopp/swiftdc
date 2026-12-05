import Foundation
import Testing
import Ccapstone
@testable import SwiftDecompilerCore

private let superLocalImages = [
    "libObjCSuperLocal.ARC.O0.dylib", "libObjCSuperLocal.ARC.O1.dylib", "libObjCSuperLocal.ARC.Os.dylib",
    "libObjCSuperLocal.MRC.O0.dylib", "libObjCSuperLocal.MRC.O1.dylib", "libObjCSuperLocal.MRC.Os.dylib",
]

private func superLocalBodies(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "SISub")
    }
    return Dictionary(functions.map { ($0.displayName, [$0.renderStructured(), $0.renderPseudo()]) },
                      uniquingKeysWith: { first, _ in first })
}

@Test(arguments: superLocalImages)
func aBoundSuperHeaderKeepsUnaliasedFrameFactsIfPresent(image: String) async throws {
    guard let bodies = try await superLocalBodies(image) else { return }
    let controls = ["initDescribing", "initReturningOther:", "initDelegating", "initOverwritten:",
                    "initEscaping:", "initKeeping:", "initAliased", "initMaybe:"]
    for selector in controls {
        for body in try #require(bodies["-[SISub \(selector)]"]) {
            #expect(!body.contains("self = [super"), "false adoption in \(image) \(selector):\n\(body)")
        }
    }
    if image.contains(".O0.") {
        for body in try #require(bodies["-[SISub initDescribing]"]) {
            #expect(body.contains("return self"), "header address erased self in \(image):\n\(body)")
        }
        for body in try #require(bodies["-[SISub initWithN:]"]) {
            #expect(body.contains("= arg0"), "header address erased the scalar argument in \(image):\n\(body)")
        }
    }
}

@Test func anUnboundSuperSpellingStillEscapesItsHeader() throws {
    // x2 is saved directly above a frame objc_super header. An opaque
    // same-name call may retain the header address and later write x2's slot.
    // The bound runtime entry reads only the header's two words.
    let words: [UInt32] = [
        0xd10103ff, 0xf90013e2, 0xa90123e0, 0x910043e0,
        0x94000000, 0xf94013e0, 0x910103ff, 0xd65f03c0,
    ]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    for bound in [false, true] {
        let instructions = decoded.map { item -> Instruction in
            var facts = Instruction.Facts()
            if item.address == 0x1010 { facts.namedABIContract = bound }
            return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                               branchTarget: item.branchTarget, detail: item.detail,
                               callee: .kept(item.address == 0x1010 ? "objc_msgSendSuper2" : nil), facts: facts)
        }
        let function = DisassembledFunction(symbol: "-[Probe initWithValue:]", demangledName: nil,
                                           startAddress: 0x1000, instructions: instructions, source: .symbol)
        let trace = ValueTracer().analyze(function, entry: .objectiveCInitializer(argumentCount: 1))
        if bound {
            #expect(trace.exitValues[0x101c] == .argument(0), "bound runtime preserves adjacent scalar")
        } else {
            #expect(trace.exitValues[0x101c] != .argument(0), "unbound same-name call may escape header")
        }
    }
}

@Test func aBoundSuperHeaderDoesNotBorrowAnotherFrameArgument() throws {
    // x0 is the private header; x2 independently passes the address of a
    // scalar local. The called IMP may keep and overwrite that other address.
    let words: [UInt32] = [
        0xd10143ff, 0xf9001be2, 0xa90123e0, 0x9100c3e2, 0x910043e0,
        0x94000000, 0xf9401be0, 0x910143ff, 0xd65f03c0,
    ]
    let data = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
    let engine = try #require(CapstoneEngine())
    let decoded = engine.disassemble(data, address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map { item -> Instruction in
        var facts = Instruction.Facts()
        if item.address == 0x1014 { facts.namedABIContract = true }
        return Instruction(address: item.address, text: item.text, controlFlow: item.controlFlow,
                           branchTarget: item.branchTarget, detail: item.detail,
                           callee: .kept(item.address == 0x1014 ? "objc_msgSendSuper2" : nil), facts: facts)
    }
    let function = DisassembledFunction(symbol: "-[Probe initWithValue:]", demangledName: nil,
                                       startAddress: 0x1000, instructions: instructions, source: .symbol)
    let trace = ValueTracer().analyze(function, entry: .objectiveCInitializer(argumentCount: 1))
    #expect(trace.exitValues[0x1020] != .argument(0), "x2's independent frame address can escape")
}
