import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A narrow result is rendered only when its low bits are proven. The
/// proof had no case for a byte swap or a shift by a register, so
/// `a.byteSwapped` on a UInt32 (`rev w0, w0`) and `a &<< n` (`lsl w0, w0,
/// w1`) rendered `return ?`, where the tracer held the exact value. The
/// Ghidra comparison's 2026-11-30 re-score found both: six rows that had
/// been correct. narrowops.swift states each function's true result.
private let images = ["libNarrowOps.dylib", "libNarrowOps.opt.dylib", "libNarrowOps.size.dylib"]

private func text(_ name: String, in image: String) async throws -> String? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("NarrowOps.\(name)(") }, "\(name) in \(image)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

@Test(arguments: images)
func aNarrowSwapOrRegisterShiftKeepsItsResultIfPresent(image: String) async throws {
    guard let swap = try await text("swap32", in: image) else { return }
    #expect(swap == "return (byteSwap32((arg0 & 0xffffffff)) & 0xffffffff)")
    #expect(try await text("shl32", in: image) == "return (((arg0 & 0xffffffff) << (arg1 & 31)) & 0xffffffff)")
    #expect(try await text("shr32", in: image) == "return (((arg0 & 0xffffffff) >>ᵁ (arg1 & 31)) & 0xffffffff)")
    #expect(try await text("sar32", in: image)
        == "return ((((((arg0 & 0xffffffff) << 32) >>ˢ 32) >>ˢ (arg1 & 31)) << 32) >>ˢ 32)")
    #expect(try await text("shl8", in: image) == "return (((arg0 & 0xffffffff) << (arg1 & 7)) & 255)")
    let swap16 = try #require(try await text("swap16", in: image))
    // Unoptimized it is `rev w8, w0; lsr w0, w8, #16`, which draws on all
    // 32 bits of a UInt16's register as this proof counts them: declined.
    #expect(swap16 == (image == "libNarrowOps.dylib" ? "return ?" : "return (byteSwap16((arg0 & 0xffffffff)) & 0xffff)"))
}

/// The proof itself: which bits of each operand a result's low bits draw on.
@Test func aNarrowResultNeedsTheBitsItsOperationDrawsOn() {
    func known(_ value: AbstractValue, as type: String, _ arguments: [Int: ValueType]) -> Bool {
        Disassembler.integerScalarValue(value, type: type, arguments: arguments) != .unknown
    }
    let count = AbstractValue.binary(.bitAnd, .argument(1), .immediate(31))
    let wide: [Int: ValueType] = [0: .unsignedInteger(64), 1: .unsignedInteger(64)]
    let narrow: [Int: ValueType] = [0: .unsignedInteger(32), 1: .unsignedInteger(64)]
    // Left: the low 32 bits come from the low 32 of the operand.
    #expect(known(.binary(.shiftLeft, .argument(0), count), as: "Swift.UInt32", narrow))
    // Right: any higher bit may come down, so the whole operand is needed.
    #expect(known(.binary(.shiftRight, .argument(0), count), as: "Swift.UInt32", wide))
    #expect(!known(.binary(.shiftRight, .argument(0), count), as: "Swift.UInt32", narrow))
    #expect(!known(.binary(.arithmeticShiftRight, .argument(0), count), as: "Swift.UInt32", narrow))
    // The count must be whole: a narrow register's upper bits are not.
    let loose: [Int: ValueType] = [0: .unsignedInteger(64), 1: .unsignedInteger(8)]
    #expect(!known(.binary(.shiftLeft, .argument(0), .argument(1)), as: "Swift.UInt32", loose))
    #expect(!known(.binary(.shiftRight, .argument(0), .argument(1)), as: "Swift.UInt32", loose))
    #expect(known(.binary(.shiftLeft, .argument(0), .argument(1)), as: "Swift.UInt32", wide))
    // A byte swap draws on its whole group: the low byte of a 16-bit swap
    // is the operand's second byte.
    let byte: [Int: ValueType] = [0: .unsignedInteger(8)]
    let half: [Int: ValueType] = [0: .unsignedInteger(16)]
    #expect(!known(.unary(.byteSwap(bits: 16), .argument(0)), as: "Swift.UInt8", byte))
    #expect(known(.unary(.byteSwap(bits: 16), .argument(0)), as: "Swift.UInt8", half))
    #expect(known(.unary(.byteSwap(bits: 16), .argument(0)), as: "Swift.UInt16", half))
    #expect(!known(.unary(.byteSwap(bits: 32), .argument(0)), as: "Swift.UInt16", half))
    #expect(known(.unary(.byteSwap(bits: 32), .argument(0)), as: "Swift.UInt32", narrow))
    #expect(!known(.unary(.byteSwap(bits: 0), .argument(0)), as: "Swift.UInt8", wide))
    // A bit reversal draws its low bits from the top of its operand.
    #expect(!known(.unary(.bitReverse(bits: 32), .argument(0)), as: "Swift.UInt8", half))
    #expect(known(.unary(.bitReverse(bits: 32), .argument(0)), as: "Swift.UInt8", narrow))
    #expect(!known(.unary(.bitReverse(bits: 16), .argument(0)), as: "Swift.UInt32", wide))
}
