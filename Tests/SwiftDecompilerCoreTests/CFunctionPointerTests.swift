import Foundation
import Testing
@testable import SwiftDecompilerCore

private let cFunctionPointerImages = ["Onone", "O", "Osize"].map { "Fixtures/Sample/libCFunctionPointer.\($0).dylib" }

private func views(_ name: String, in path: String) async throws -> [String]? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix("CFunctionPointer.\(name)(") }, "no \(name)")
    return [function.renderStructured(), function.renderPseudo()]
}

/// cfunctionpointer.swift at three levels. A `@convention(c)` formal is one
/// integer register, so `applyC(f, x, sentinel)` has x in w1 and sentinel
/// in x2. With no footprint the pointer and everything after it were
/// unplaced: the entry seeded nothing and `cfpSink(Int(r), sentinel)` read
/// `cfpSink(…, ?)`.
@Test(arguments: cFunctionPointerImages)
func anEntryPlacesTheFormalsAfterACFunctionPointerIfPresent(path: String) async throws {
    guard let views = try await views("applyC", in: path) else { return }
    for text in views {
        #expect(text.contains(", arg2)\n"), Comment(rawValue: text))
        // The call through the pointer is outlined at -Osize.
        if !path.hasSuffix("Osize.dylib") {
            #expect(text.contains("recovered_args: [arg1, …]"), Comment(rawValue: text))
        }
    }
}

/// A call to it places the arguments after the pointer: `applyC(f, x &+ 1,
/// sentinel &+ 7)` and `applyC({ $0 &* 3 }, 5, 99)` read `applyC(?, ?, ?)`.
/// The pointer's one register is the parameter itself, so the pointer
/// handed on is `arg0`, where it read `?`.
@Test(arguments: cFunctionPointerImages)
func aCallPlacesTheArgumentsAfterACFunctionPointerIfPresent(path: String) async throws {
    guard let forwarded = try await views("passOnC", in: path),
          let owned = try await views("useOwnedC", in: path) else { return }
    for text in forwarded {
        #expect(text.contains("CFunctionPointer.applyC(arg0, ((((arg1 & 0xffffffff) + 1) << 32) >>ˢ 32), (arg2 + 7))"),
                Comment(rawValue: text))
    }
    for text in owned { #expect(text.contains(", 5, 99)\n"), Comment(rawValue: text)) }
}

/// An Optional of a C pointer is not claimed: what follows it stays
/// unplaced.
@Test(arguments: cFunctionPointerImages)
func anOptionalCFunctionPointerPlacesNothingIfPresent(path: String) async throws {
    guard let views = try await views("applyOptionalC", in: path) else { return }
    for text in views { #expect(text.contains("CFunctionPointer.cfpSink(?, ?)"), Comment(rawValue: text)) }
}

/// The footprint on its own: one register for a type that is a C function
/// pointer as a whole, and nothing for a block, a thin function, an
/// Optional of one, or a type that only mentions one.
@Test func onlyACFunctionPointerHasTheOneWordFootprint() {
    for type in ["@convention(c) (Swift.Int32) -> Swift.Int32", "@convention(c) @Sendable (Swift.Int32) -> Swift.Int32",
                 "@convention(c) (Swift.Int, Swift.Int) -> Swift.Int", "@convention(c) () -> ()"] {
        #expect(SwiftLowering.isCFunctionPointer(type), "\(type)")
        #expect(Disassembler.integerRegisterFootprint(ofParameterType: type) == 1, "\(type)")
    }
    for type in ["@convention(block) (Swift.Int32) -> Swift.Int32", "@convention(thin) (Swift.Int32) -> Swift.Int32",
                 "Swift.Optional<@convention(c) (Swift.Int32) -> Swift.Int32>",
                 "(@convention(c) (Swift.Int) -> Swift.Int, Swift.Int)", "@convention(c) Swift.Int", "@convention(c)"] {
        #expect(!SwiftLowering.isCFunctionPointer(type), "\(type)")
    }
    // A thick closure that takes a C pointer is no C pointer.
    #expect(!SwiftLowering.isCFunctionPointer("(@convention(c) (Swift.Int32) -> Swift.Int32, Swift.Int32) -> Swift.Int32"))
}
