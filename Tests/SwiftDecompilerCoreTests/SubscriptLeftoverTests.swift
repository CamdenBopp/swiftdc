import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A subscript setter is `(newValue, indices…) -> ()` with `self` in x20.
/// Its call is laid out by position, and a register after its value and
/// indices that still held one of the caller's own parameters printed as
/// one more argument: `setSeven(g, i, k) { g[i] = 7 }` read
/// `Grid.subscript.setter(self: arg0, 7, arg1, arg2)`.

private func ceiling(_ callee: String, mayRead: Int) -> Int? {
    Disassembler.subscriptSetterCallCeiling(
        callee: callee, mayRead: mayRead, enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex())
}

@Test func aSubscriptSetterTakesItsValueAndItsIndices() {
    #expect(ceiling("M.Grid.subscript.setter : (Swift.Int) -> Swift.Int", mayRead: 0) == 2)
    #expect(ceiling("M.Grid.subscript.setter : (Swift.Int, Swift.Int) -> Swift.Int", mayRead: 1) == 3)
    // A String is two words, and a Double travels in d0.
    #expect(ceiling("M.Names.subscript.setter : (Swift.Int) -> Swift.String", mayRead: 0) == 3)
    #expect(ceiling("M.Curve.subscript.setter : (Swift.Double) -> Swift.Int", mayRead: 0) == 1)
}

@Test func aRegisterTheSettersBodyMayReadIsKept() {
    // A `nonmutating set` takes its value type's words after the indices.
    #expect(ceiling("M.Ref.subscript.setter : (Swift.Int) -> Swift.Int", mayRead: 3) == 3)
    #expect(ceiling("M.Ref.subscript.setter : (Swift.Int) -> Swift.Int", mayRead: 8) == 8)
}

@Test func aSetterWithAFormalOfUnknownWordsBoundsNothing() {
    #expect(ceiling("M.Grid.subscript.setter : (M.Pair) -> Swift.Int", mayRead: 0) == nil)
    #expect(ceiling("M.Grid.subscript.setter : (Swift.Int) -> M.Pair", mayRead: 0) == nil)
}

@Test func onlyASubscriptSetterHasThisCeiling() {
    #expect(ceiling("M.Grid.subscript.getter : (Swift.Int) -> Swift.Int", mayRead: 0) == nil)
    #expect(ceiling("M.Grid.subscript.modify : (Swift.Int) -> Swift.Int", mayRead: 0) == nil)
    #expect(ceiling("M.Grid.put(Swift.Int, Swift.Int) -> ()", mayRead: 0) == nil)
    #expect(ceiling("M.Grid.count.setter : Swift.Int", mayRead: 0) == nil)
}

@Test func aSubscriptSetterCallShowsNoLeftoverRegisterIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libSubscriptLeftover.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else { continue }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("SubscriptLeftover.\(name)(") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // v is in x0 and still in x2: x2 is not an argument.
            let cell = try body("setCell", flat: flat)
            #expect(cell.contains("Grid.subscript.setter(self: arg0, arg2, arg1)"), Comment(rawValue: cell))
            // k, never passed, is still in x2.
            let seven = try body("setSeven", flat: flat)
            #expect(seven.contains("Grid.subscript.setter(self: arg0, 7, arg1)"), Comment(rawValue: seven))
            // A struct's mutating setter takes self by address in x20.
            let row = try body("setRow", flat: flat)
            #expect(row.contains("Row.subscript.setter(self: arg0, arg2, arg1)"), Comment(rawValue: row))
            // A nonmutating one takes self's word after the index: kept.
            let ref = try body("setRef", flat: flat)
            #expect(ref.contains("Ref.subscript.setter(arg2, arg1, arg0.g)"), Comment(rawValue: ref))
        }
    }
}
