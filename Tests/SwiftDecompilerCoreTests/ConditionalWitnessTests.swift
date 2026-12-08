import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint #130 (G03-c): a method of a constrained extension of a generic
/// struct (`extension Wrap: P where T: Q`) receives the extension's
/// witness tables right after Self's metadata, in signature order; the
/// conformance's witness thunk passes them from the conditional words
/// before its own table. A call through one names its requirement.
private func conditionalViews(_ path: String) async throws -> (String) throws -> [String] {
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    return { prefix in
        let function = try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(path): \(prefix)")
        return [function.renderPseudo(), function.renderStructured()]
    }
}

@Test(arguments: ["Onone", "O"])
func anExtensionMethodsConditionalTableNamesItsRequirementIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libCondWitness.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let views = try await conditionalViews(path)
    let wrap = "(extension in CondWitness):CondWitness.Wrap<A where A: CondWitness.Q>."
    let pair = "(extension in CondWitness):CondWitness.Pair< where A: CondWitness.Q, B: CondWitness.R>."
    for text in try views(wrap + "p()") {
        #expect(text.contains("let r0 = CondWitness.Q requirement 0 (method) witness for A(self: self, "), "\(text)")
        #expect(text.contains("return (r0 + 31)"), "\(text)")
    }
    // A formal first: n in x0, the metadata in x1, the table in x2.
    for text in try views(wrap + "plus(") {
        #expect(text.contains("let r0 = CondWitness.Q requirement 0 (method) witness for A(self: self, "), "\(text)")
        #expect(text.contains("return (r0 + arg0)"), "\(text)")
    }
    // Two requirements: A's Q table in x1, B's R table in x2.
    for text in try views(pair + "p()") {
        #expect(text.contains("let r0 = CondWitness.Q requirement 0 (method) witness for A(self: self, "), "\(text)")
        #expect(text.contains("let r1 = CondWitness.R requirement 0 (method) witness for B("), "\(text)")
        #expect(!text.contains("unresolved call"), "\(text)")
    }
}

/// Boxed's own `T: Q` is fulfilled by its metadata, so only some of the
/// extension's tables are passed; a class's method gets Self's metadata
/// from its isa. Neither layout is modelled, so nothing is named. Past
/// seven formals the metadata takes x7 and the table is on the stack,
/// which is not seeded: x8 is no argument register.
@Test(arguments: ["Onone", "O"])
func otherConditionalLayoutsNameNothingIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libCondWitness.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let views = try await conditionalViews(path)
    for prefix in ["(extension in CondWitness):CondWitness.Boxed< where A: CondWitness.R>.both()",
                   "(extension in CondWitness):CondWitness.Holder<A where A: CondWitness.Q>.held()",
                   "(extension in CondWitness):CondWitness.Wrap<A where A: CondWitness.Q>.seven(",
                   "(extension in CondWitness):CondWitness.Wrap<A where A: CondWitness.Q>.sevenOut("] {
        for text in try views(prefix) {
            #expect(text.contains("unresolved call"), "\(prefix): \(text)")
            #expect(!text.contains("requirement"), "\(prefix): \(text)")
        }
    }
    // sevenOut's x8 is its result's address: the fields are the result's.
    for text in try views("(extension in CondWitness):CondWitness.Wrap<A where A: CondWitness.Q>.sevenOut(") {
        #expect(text.contains("Five(a: ") || text.contains("Five.init(a:b:c:d:e:)("), "\(text)")
        #expect(text.contains("(arg0 + arg1)") || text.contains("(arg1 + arg0)"), "\(text)")
    }
}
