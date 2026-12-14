import Foundation
import Testing
@testable import SwiftDecompilerCore

private let blockFormalImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libBlockFormal.\($0).dylib" }

private func views(_ name: String, in path: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("BlockFormal.\(name)(") }, "no \(name)")
    return [function.renderStructured(), function.renderPseudo()]
}

/// blockformal.swift at three levels. A `@convention(block)` formal is one
/// integer register, so `callBlock(b, x, sentinel)` has x in w1 and
/// sentinel in x2. With no footprint the block and everything after it
/// were unplaced: `bfSink(Int(r), sentinel)` read `bfSink(…, ?)`.
@Test(arguments: blockFormalImages)
func anEntryPlacesTheFormalsAfterABlockIfPresent(path: String) async throws {
    guard let views = try await views("callBlock", in: path) else { return }
    for text in views { #expect(text.contains(", arg2)\n"), Comment(rawValue: text)) }
}

/// A call to it places the arguments after the block: `callBlock(b, x &+
/// 1, sentinel &+ 7)`, `callBlock({…}, 5, 99)` and `callBlock({…}, 6, 98)`
/// read `callBlock(?, ?, ?)`.
@Test(arguments: blockFormalImages)
func aCallPlacesTheArgumentsAfterABlockIfPresent(path: String) async throws {
    guard let forwarded = try await views("passOnBlock", in: path), let owned = try await views("useOwnedBlock", in: path),
          let capturing = try await views("useCapturingBlock", in: path) else { return }
    for text in forwarded {
        #expect(text.contains(", ((((arg1 & 0xffffffff) + 1) << 32) >>ˢ 32), (arg2 + 7))"), Comment(rawValue: text))
    }
    for text in owned { #expect(text.contains(", 5, 99)\n"), Comment(rawValue: text)) }
    for text in capturing { #expect(text.contains(", 6, 98)\n"), Comment(rawValue: text)) }
}

/// An Optional of a block is not claimed: what follows it stays unplaced.
@Test(arguments: blockFormalImages)
func anOptionalBlockPlacesNothingIfPresent(path: String) async throws {
    guard let views = try await views("takeOptionalBlock", in: path) else { return }
    for text in views { #expect(text.contains("BlockFormal.bfSink(?, ?)"), Comment(rawValue: text)) }
}

/// The footprint on its own: one register for a type that is a block as a
/// whole, and nothing for a thin function, an Optional of a block, or a
/// type that only mentions one.
@Test func onlyABlockHasTheBlockFootprint() {
    for type in ["@convention(block) (Swift.Int32) -> Swift.Int32", "@convention(block) @Sendable (Swift.Int) -> ()",
                 "@convention(block) () -> ()"] {
        #expect(SwiftLowering.isBlockObject(type), "\(type)")
        #expect(Disassembler.integerRegisterFootprint(ofParameterType: type) == 1, "\(type)")
    }
    for type in ["@convention(thin) (Swift.Int32) -> Swift.Int32",
                 "Swift.Optional<@convention(block) (Swift.Int32) -> Swift.Int32>",
                 "(@convention(block) (Swift.Int) -> Swift.Int, Swift.Int)", "@convention(block) Swift.Int",
                 "@convention(block)"] {
        #expect(!SwiftLowering.isBlockObject(type), "\(type)")
        #expect(Disassembler.integerRegisterFootprint(ofParameterType: type) != 1, "\(type)")
    }
    #expect(!SwiftLowering.isBlockObject("@convention(c) (Swift.Int32) -> Swift.Int32"))
    // A thick closure that takes a block is no block.
    #expect(!SwiftLowering.isBlockObject("(@convention(block) (Swift.Int32) -> Swift.Int32, Swift.Int32) -> Swift.Int32"))
}
