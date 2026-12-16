import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A runtime entry is a C function, and its type operand is an argument it
/// was written with. The rule that hides the generic metadata a Swift call
/// passes after its formals dropped it: `swift_willThrowTypedImpl(local_18,
/// type metadata for F3Errors.Coded, <witness table>)` read
/// `swift_willThrowTypedImpl(local_18)`.
@Test func aRuntimeCallKeepsItsTypeOperands() {
    typealias F = DisassembledFunction
    let arguments = ["r0", "type metadata for M.E", "protocol witness table for M.E : Swift.Error in M"]
    #expect(F.strippingGenericPlumbing(arguments, callee: "swift_willThrowTypedImpl") == arguments)
    // A Swift callee's trailing metadata is still its generic plumbing,
    // whatever its name starts with, and so is a call with no callee given.
    #expect(F.strippingGenericPlumbing(arguments, callee: "M.swift_like<A>(A) -> ()") == ["r0"])
    #expect(F.strippingGenericPlumbing(arguments, callee: "M.take<A>(A) -> ()") == ["r0"])
    #expect(F.strippingGenericPlumbing(arguments) == ["r0"])
    #expect(F.isRuntimeEntry("swift_arrayInitWithCopy"))
    #expect(!F.isRuntimeEntry("_swift_stdlib_reportFatalError"))
    #expect(!F.isRuntimeEntry("swift_once.getter : Swift.Int"))

    // The nested strip reads the callee from the text before the group.
    #expect(F.strippingNestedPlumbing("swift_arrayInitWithCopy(a, b, n, type metadata for M.T)")
            == "swift_arrayInitWithCopy(a, b, n, type metadata for M.T)")
    #expect(F.strippingNestedPlumbing("let r0 = g(swift_arrayDestroy(a, n, type metadata for M.T), type metadata for M.T)")
            == "let r0 = g(swift_arrayDestroy(a, n, type metadata for M.T))")
    #expect(F.strippingNestedPlumbing("M.swift_like(a, type metadata for M.T)") == "M.swift_like(a)")
    // The callee is the name alone, not the statement it ends.
    #expect(F.strippingNestedPlumbing("let r0 = swift_dynamicCastClass(a, type metadata for M.T)")
            == "let r0 = swift_dynamicCastClass(a, type metadata for M.T)")
}

/// genericmetatypecast.swift at -O: `t is Array<T>.Type` is
/// `swift_dynamicCastMetatype(t, <Array<T>'s metadata>)`. Without its
/// target it read `swift_dynamicCastMetatype(arg0) != 0`, a cast to
/// nothing, both as the returned comparison and as a bound result.
@Test func aMetatypeCastKeepsItsTargetIfPresent() async throws {
    for name in ["libGenericMetatypeCast.O.dylib", "libGenericMetatypeCast.Onone.dylib"] {
        let path = "Fixtures/Sample/\(name)"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        let function = try #require(functions.first { $0.displayName.hasPrefix("GenericMetatypeCast.isArrayOf<A>(") })
        for view in [function.renderStructured(), function.renderPseudo()] {
            #expect(view.contains("swift_dynamicCastMetatype(arg0, type metadata accessor for Swift.Array(0, type metadata for A))"),
                    Comment(rawValue: view))
        }
    }
}

/// f3errors.swift at -O: a typed throw hands the runtime the error's type.
@Test func aTypedThrowNamesItsErrorTypeIfPresent() async throws {
    let path = "Fixtures/Sample/libF3Errors.O.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    for render in [{ (f: DisassembledFunction) in f.renderStructured() }, { $0.renderPseudo() }] {
        let function = try #require(functions.first { $0.displayName.hasPrefix("F3Errors.tPlainVoid(") })
        let calls = render(function).components(separatedBy: "\n").filter { $0.contains("swift_willThrowTypedImpl(") }
        #expect(!calls.isEmpty)
        for call in calls {
            #expect(call.contains(", type metadata for F3Errors.Plain, lazy protocol witness table accessor for type F3Errors.Plain"),
                    Comment(rawValue: call))
        }
    }
}
