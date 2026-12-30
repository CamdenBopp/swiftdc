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

    /// `s.method(Int8.self, a)` calls a specialization that takes `a` in
    /// x0 and `self.v` in x1 (droppedargs.swift). It printed
    /// `Holder.method<A>(arg1)`: one argument for a method of a struct,
    /// and nothing for the receiver.
    @Test func aSpecializedMembersCallHasAReceiverIfPresent() async throws {
        guard let text = try await pseudo("libDroppedArgs.dylib", "DroppedArgs.useHolder(") else { return }
        #expect(text.contains("of DroppedArgs.Holder.method<A>(self: ?, arg1)\n"), Comment(rawValue: text))
        // A specialized free function has none.
        guard let free = try await pseudo("libDroppedArgs.dylib", "DroppedArgs.useChosen(") else { return }
        #expect(free.contains("of DroppedArgs.chosen<A>(arg0, arg1)\n"), Comment(rawValue: free))
    }
}

/// A witness-table call on an instance requirement takes the conforming
/// value in x20, whichever way the call is named. `describe(any Shape &
/// Named)` (comparison corpus, packs g) printed `G.Named requirement 0
/// (getter) witness for arg0()` with the payload in x20 (`mov x20, x0;
/// blr x8`): a call on nothing.
@Test func aWitnessCallOnAnInstanceRequirementMarksItsReceiver() {
    func unplaced(_ callee: String, _ arguments: [String] = []) -> Bool {
        Disassembler.receiverIsUnplaced(callee: callee, printed: arguments)
    }
    #expect(unplaced("M.Named requirement 0 (getter) witness for arg0"))
    #expect(unplaced("M.Shape requirement 1 (method) witness for arg0", ["arg1"]))
    #expect(unplaced("M.Box requirement 2 (setter) witness for A", ["arg0"]))
    #expect(unplaced("M.Shape.area() witness for arg0"))
    #expect(unplaced("M.Named.name.getter witness for A"))
    // A static requirement and an initializer take no receiver register.
    #expect(!unplaced("M.Maker requirement 0 (method, static) witness for A"))
    #expect(!unplaced("M.Maker requirement 1 (init) witness for A"))
    #expect(!unplaced("static M.Maker.make() witness for A"))
    #expect(!unplaced("M.Maker.init(seed:) witness for A", ["arg0"]))
    // A list left open hides no receiver.
    #expect(!unplaced("M.Named requirement 0 (method) witness for arg0", ["…"]))
    // Other names that hold the words.
    #expect(!unplaced("destroy value witness for arg1.Element", ["arg0"]))
    #expect(!Disassembler.isInstanceRequirementWitnessCall("protocol witness for M.P.f() -> () in conformance M.S : M.P in M"))
}
