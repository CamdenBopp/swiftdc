import Foundation
import Testing
@testable import SwiftDecompilerCore

private let floatSelfImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libFloatSelf.\($0).dylib" }

/// floatself.swift at three levels. A member an extension adds to a float
/// takes `self` in a v register, so its integer formals are the registers
/// from x0 and nothing after them, the receiver unknown: `x.scaled(k)`, made by `mov x0, x1; b`,
/// read `scaled(arg2, arg2)`, the formal and its source still in x1.
@Test(arguments: floatSelfImages)
func aFloatsExtensionMemberTakesItsFormalsOnlyIfPresent(path: String) async throws {
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("FloatSelf.\(name)(") }, "no \(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    for text in try views("useThird") {
        #expect(text.contains("Swift.Double.scaled(self: ?, arg2) + arg1)"), Comment(rawValue: text))
    }
    for text in try views("tailThird") {
        #expect(text.contains("return (extension in FloatSelf):Swift.Double.scaled(self: ?, arg2)\n"), Comment(rawValue: text))
    }
    for text in try views("tailFloat") {
        #expect(text.contains("Swift.Float.scaledF(self: ?, arg2)\n"), Comment(rawValue: text))
    }
    for text in try views("tailHalf") {
        #expect(text.contains("Swift.Float16.scaledH(self: ?, arg2)\n"), Comment(rawValue: text))
    }
    // The Double formal from d0 and the Int from x0: `x.mixed(y, k)`.
    for text in try views("tailMixed") {
        #expect(text.contains("Swift.Double.mixed(self: ?, arg1, arg3)\n"), Comment(rawValue: text))
    }
    // Two integer formals, each from its own register: `x.pair(k, n)`.
    for text in try views("tailPair") {
        #expect(text.contains("Swift.Double.pair(self: ?, arg2, arg1)\n"), Comment(rawValue: text))
    }
    // A mutating member's `self` is an address in x20.
    for text in try views("tailBump") {
        #expect(text.contains("Swift.Double.bump(self: local_"), Comment(rawValue: text))
        #expect(text.contains(", arg2)\n"), Comment(rawValue: text))
    }
    // A String formal is no one-register scalar: left as found. Its two
    // words and the Int are the formals, so the receiver is not among them.
    for text in try views("tailTagged") {
        #expect(text.contains("Swift.Double.tagged(self: ?, ?, ?, arg2)\n"), Comment(rawValue: text))
    }
}

/// Which receivers are one floating-point register by name.
@Test func onlyAStandardFloatReceiverIsOneFloatRegister() {
    for name in ["Swift.Double", "Swift.Float", "Swift.Float16"] {
        #expect(Disassembler.extensionReceiverIsOneFloat(name), "\(name)")
    }
    for name in ["Swift.Int", "Swift.String", "M.Pair", "Swift.Array<Swift.Double>", "Swift.Float80", ""] {
        #expect(!Disassembler.extensionReceiverIsOneFloat(name), "\(name)")
    }
}
