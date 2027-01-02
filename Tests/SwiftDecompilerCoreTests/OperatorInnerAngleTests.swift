import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An operator whose name has an angle after its first character (`|>`,
/// `~>`, `=>`, `-<`, `&>>`) had no signature: only an angle straight after
/// the qualifier's dot started an operator's name, so the `>` of `|>`
/// closed a nesting that never opened. `static OpAngle.V.|> infix(OpAngle.V,
/// OpAngle.V) -> Swift.Bool` read `return (arg0 < arg3)`, a fourth
/// parameter of two, and a call to `OpAngle.|> infix(Swift.Int, Swift.Int)
/// -> Swift.Int` printed that whole name as its callee.

@Test(arguments: [
    ("static M.V.|> infix(M.V, M.V) -> Swift.Bool", "static M.V.|> infix(M.V, M.V)", "Swift.Bool"),
    ("M.~> infix(Swift.Double, Swift.Int) -> Swift.Double", "M.~> infix(Swift.Double, Swift.Int)", "Swift.Double"),
    // The parameter's own arrow was the first at depth zero.
    ("M.=> infix(Swift.Int, (Swift.Int) -> Swift.Int) -> (Swift.Int, Swift.Int)",
     "M.=> infix(Swift.Int, (Swift.Int) -> Swift.Int)", "(Swift.Int, Swift.Int)"),
    ("M.-< infix(Swift.Int, Swift.Int) -> Swift.Int", "M.-< infix(Swift.Int, Swift.Int)", "Swift.Int"),
    ("static M.V.&>> infix(M.V, M.V) -> Swift.Int", "static M.V.&>> infix(M.V, M.V)", "Swift.Int"),
    ("static Swift.FixedWidthInteger.&<< infix(A, A) -> A", "static Swift.FixedWidthInteger.&<< infix(A, A)", "A"),
    // A generic clause after the fixity still nests and closes.
    ("static M.Box.|> infix<A>(M.Box<A>, M.Box<A>) -> Swift.Bool", "static M.Box.|> infix<A>(M.Box<A>, M.Box<A>)", "Swift.Bool"),
    // A dot is no start: it also ends a variadic parameter.
    ("M.sum(Swift.Int..., Swift.Array<Swift.Int>) -> Swift.Int", "M.sum(Swift.Int..., Swift.Array<Swift.Int>)", "Swift.Int"),
    ("static Swift.Comparable...< infix(A, A) -> Swift.Range<A>", "static Swift.Comparable...< infix(A, A)", "Swift.Range<A>"),
])
func anOperatorNamesInnerAngleIsNoNesting(name: String, head: String, result: String) {
    let text = DisassembledFunction.textSignature(name)
    #expect(text?.head == head)
    #expect(text?.result == result)
}

@Test func anOperatorsNameStartsAtAnOperatorCharacterOtherThanADot() {
    for character in "/=-+!*%<>&|^~?" { #expect(DisassembledFunction.startsOperatorName(character)) }
    for character in ".()[]`_aZ0 $" { #expect(!DisassembledFunction.startsOperatorName(character)) }
}

@Test func anOperatorWithAnInnerAngleHasItsSignatureIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libOpAngle.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix(name) == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // `cmp x0, x3`: l.a against r.b, as the twin reads `cmp x1, x2`.
            let pipe = try body("static OpAngle.V.|> infix(", flat: flat)
            #expect(!pipe.contains("arg3"), Comment(rawValue: pipe))
            #expect(pipe.contains("return (arg0.a < arg1.b)"), Comment(rawValue: pipe))
            let twin = try body("static OpAngle.V.pipe(", flat: flat)
            #expect(twin.contains("return (arg0.b < arg1.a)"), Comment(rawValue: twin))
            // `scvtf d1, x0; fadd d0, d0, d1`: the Int is the second parameter.
            let tilde = try body("OpAngle.~> infix(", flat: flat)
            #expect(tilde.contains("return (arg0 + Double(arg1))"), Comment(rawValue: tilde))
            // The callee is its name, and its arguments are its two Ints.
            let use = try body("OpAngle.usePipe(", flat: flat)
            #expect(use.contains("OpAngle.|> infix(arg1, arg0)"), Comment(rawValue: use))
            #expect(!use.contains("-> Swift.Int("), Comment(rawValue: use))
        }
    }
}
