import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A getter's mangled name carries no effects, so `get`, `get throws` and
/// `get throws(E)` print the same name and no signature says the function
/// throws. Its `ret` with x21 proven set is a throw all the same. `get
/// throws(Fault) { if n < 0 { throw .high }; return n &* 9 }` ends `mov
/// w0, #2; mov w21, #1; ret` and read `return 2`: the error's case tag as
/// the Int the getter returns.

@Test func onlyAGettersNameHidesThatItThrows() {
    #expect(Disassembler.getterNameHidesThrows("M.Dial.typed.getter : Swift.Int"))
    #expect(Disassembler.getterNameHidesThrows("static M.Dial.shared.getter : M.Dial"))
    // A subscript's getter prints a signature, still without effects.
    #expect(Disassembler.getterNameHidesThrows("M.Grid.subscript.getter : (Swift.Int) -> Swift.Int"))
    // Storage of function type: the arrow is the storage's.
    #expect(Disassembler.getterNameHidesThrows("M.Box.transform.getter : (Swift.Int) -> Swift.Int"))

    // A function, a closure and an initializer print their own effects.
    #expect(!Disassembler.getterNameHidesThrows("M.pick(Swift.Int) throws -> Swift.Int"))
    #expect(!Disassembler.getterNameHidesThrows("M.pick(Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.getterNameHidesThrows(
        "closure #1 (Swift.Int) -> Swift.Int in M.Dial.typed.getter : Swift.Int"))
    // A setter cannot throw.
    #expect(!Disassembler.getterNameHidesThrows("M.Dial.typed.setter : Swift.Int"))
    // An @objc thunk returns by the Objective-C convention.
    #expect(!Disassembler.getterNameHidesThrows("@objc M.Dial.typed.getter : Swift.Int"))
    #expect(!Disassembler.getterNameHidesThrows("sub_1000"))
    #expect(!Disassembler.getterNameHidesThrows(nil))
}

@Test func aGettersExitWithTheErrorRegisterSetIsAThrowIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libThrowSites.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ThrowSites.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // `mov w0, #2; mov w21, #1; ret`: a throw, and no Int of 2.
            let typed = try body("Dial.typed.getter", flat: flat)
            #expect(typed.contains("throw ?"), Comment(rawValue: "\(level)\n\(typed)"))
            #expect(!typed.contains("return 2"), Comment(rawValue: "\(level)\n\(typed)"))
            // Its other exit never writes x21 and still returns 9n.
            #expect(
                typed.contains(level == "Onone" ? "return (9 * self.n)" : "return (self.n + (self.n << 3))"),
                Comment(rawValue: "\(level)\n\(typed)"))

            // x21 at this exit is the callee's, which nothing here proves
            // set: the exit is not a proven throw.
            let relayed = try body("Dial.relayed.getter", flat: flat)
            #expect(!relayed.contains("throw"), Comment(rawValue: "\(level)\n\(relayed)"))

            // An untyped throw from a getter is a throw too. Its value is
            // not named: nothing says the getter's error is untyped, and
            // a typed one leaves x21 a flag. At -Osize the throw leaves
            // through an outlined tail and the exit is not proven.
            if level != "Osize" {
                let made = try body("Dial.made.getter", flat: flat)
                #expect(made.contains("throw ?"), Comment(rawValue: "\(level)\n\(made)"))
                #expect(!made.contains("return ?"), Comment(rawValue: "\(level)\n\(made)"))
                // The exit spells no value, so the hook is the call's one
                // reader and the call is not bound for it.
                #expect(made.contains("swift_willThrow(ThrowSites.makeFault(self.n))"), Comment(rawValue: "\(level)\n\(made)"))
                #expect(!made.contains("let r0"), Comment(rawValue: "\(level)\n\(made)"))
                #expect(
                    made.contains(level == "Onone" ? "return (11 * self.n)" : "return (self.n * 11)"),
                    Comment(rawValue: "\(level)\n\(made)"))
            }
        }
    }
}
