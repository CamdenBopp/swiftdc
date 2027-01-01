import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The array-literal intrinsics were recognised by a substring of the
/// callee's name, so a function that only contains the spelling was one.
/// `log_finalizeUninitializedArrayCount(x) &+ 5` read `return (arg0 + 5)`
/// with no call (the intrinsic hands its argument back), and
/// `use(my_allocateUninitializedArrayPool(3))` read `[…]` and `use(?)`
/// (valuesweep.swift).

@Test func onlyTheStandardLibrarysFunctionIsAnArrayIntrinsic() {
    func allocates(_ name: String) -> Bool {
        DisassembledFunction.isArrayLiteralIntrinsic(name, "_allocateUninitializedArray")
    }
    func finalizes(_ name: String) -> Bool {
        DisassembledFunction.isArrayLiteralIntrinsic(name, "_finalizeUninitializedArray")
    }
    let allocate = "Swift._allocateUninitializedArray<A>(Builtin.Word) -> (Swift.Array<A>, Builtin.RawPointer)"
    let finalize = "Swift._finalizeUninitializedArray<A>(__owned Swift.Array<A>) -> Swift.Array<A>"
    #expect(allocates(allocate) && !finalizes(allocate))
    #expect(finalizes(finalize) && !allocates(finalize))
    // After a specialization clause, and the outlined copy a test pins.
    #expect(allocates("generic specialization <Swift.Int> of " + allocate))
    #expect(finalizes("generic specialization <Swift.Int> of " + finalize))
    #expect(allocates("outlined copy of " + allocate))
    // A function that shares the spelling.
    #expect(!allocates("M.my_allocateUninitializedArrayPool(Swift.Int) -> M.Pool"))
    #expect(!finalizes("M.log_finalizeUninitializedArrayCount(Swift.Int) -> Swift.Int"))
    #expect(!finalizes("M._finalizeUninitializedArray<A>(__owned Swift.Array<A>) -> Swift.Array<A>"))
    // A type named Swift in another module.
    #expect(!finalizes("M.Swift._finalizeUninitializedArray<A>(__owned Swift.Array<A>) -> Swift.Array<A>"))
    #expect(DisassembledFunction.arrayLiteralPlaceholder(callee: allocate) == "[…]")
    #expect(DisassembledFunction.arrayLiteralPlaceholder(callee: "M.log_finalizeUninitializedArrayCount(Swift.Int) -> Swift.Int") == nil)
}

@Test func aFunctionThatSharesAnArrayIntrinsicsNameIsAnOrdinaryCallIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libValueSweep.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ValueSweep.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // x0 after the call is its result, not its argument.
            let finalize = try body("callsLookalikeFinalize(", flat: flat)
            #expect(!finalize.contains("return (arg0 + 5)"), Comment(rawValue: finalize))
            #expect(finalize.contains("ValueSweep.log_finalizeUninitializedArrayCount(arg0)"), Comment(rawValue: finalize))
            // The call is shown, and no literal is.
            let allocate = try body("callsLookalikeAllocate(", flat: flat)
            #expect(!allocate.contains("[…]"), Comment(rawValue: allocate))
            #expect(allocate.contains("ValueSweep.my_allocateUninitializedArrayPool(3)"), Comment(rawValue: allocate))
            // A store through a lookalike's result is a store, not an
            // element of a literal: the tracer tags only the intrinsic.
            let stores = try body("storesThroughLookalike(", flat: flat)
            #expect(!stores.contains("[…]"), Comment(rawValue: stores))
            #expect(stores.contains("mem64[r0 + 0x20] = arg0"), Comment(rawValue: stores))
            // The real intrinsic is still folded into its literal.
            if level == "Onone" {
                let literal = try body("litInts(", flat: flat)
                #expect(literal.contains("ValueSweep.sinkInts([arg0, 7, 8, 9, 10])"), Comment(rawValue: literal))
                #expect(!literal.contains("UninitializedArray"), Comment(rawValue: literal))
            }
        }
    }
}
