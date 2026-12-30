import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call that takes a receiver and shows none says so (`self: ?`), where
/// the count of printed arguments would otherwise hide it.
struct ReceiverMarkerTests {
    private func pseudo(_ image: String, _ prefix: String) async throws -> String? {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else { return nil }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        return try #require(functions.first { $0.displayName.hasPrefix(prefix) }).renderPseudo()
    }

    /// A `modify` accessor's ramp takes the caller's frame buffer in x0
    /// and `self`, which is `inout`, by address in x20. The buffer was
    /// counted as the receiver's word: `Array.subscript.modify(local_68, ?)`
    /// has one formal and two printed arguments, and read as complete.
    /// In both functions x20 holds the receiver at the call: the setter's
    /// own `self`, never moved.
    @Test func aModifyAccessorsFrameBufferIsNotItsReceiverIfPresent() async throws {
        guard let setter = try await pseudo("libKeyPathHelper.Onone.dylib", "KPH.G.subscript.setter"),
              let slot = try await pseudo("libDynReplAsync.O.dylib", "DynReplAsync.Box.slot.setter")
        else { return }
        #expect(setter.contains("Swift.Array.subscript.modify(self: ?, local_68, ?)\n"), Comment(rawValue: setter))
        #expect(slot.contains("DynReplAsync.Box.slot.modify(self: ?, local_40)\n"), Comment(rawValue: slot))
    }
}
