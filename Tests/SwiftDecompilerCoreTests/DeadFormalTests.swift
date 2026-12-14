import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C07-b. A clone that drops an unused formal prints its
/// original's signature and has no register for the dead one. The
/// clone's own body was not seeded, so `<Arg[0] = Dead> of f(Int, Int)`,
/// whose body is `live &* 23`, rendered `return ?`. deadformal.swift
/// states what each function returns.
@Test func aCloneWithoutADeadFormalKeepsTheSourceNumbersIfPresent() async throws {
    let path = "Fixtures/Sample/libDeadFormal.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    func clone(_ name: String) throws -> String {
        let function = try #require(functions.first {
            $0.displayName.hasPrefix("function signature specialization <") && $0.displayName.contains(" of DeadFormal.\(name)(")
        }, "\(name)")
        return function.renderStructured() + "\n" + function.renderPseudo()
    }
    // The second formal is in x0, and it is still arg1.
    #expect(try clone("f").contains("return (arg1 * 23)"))
    // The dead formal is in the middle: arg0 is x0 and arg2 is x1.
    #expect(try clone("g").contains("return (arg0 - arg2)"))
    #expect(try clone("h").contains("return (arg2 ^ 9)"))
    // A dead Double gives up d0, and the Int keeps x0.
    #expect(try clone("d").contains("return (arg2 + arg1.bitPattern)"))
    // A dead String gives up two registers.
    #expect(try clone("s").contains("return (arg1 + 31)"))
    // A tuple formal: `Arg[n]` does not count formals, and nothing is placed.
    let tuple = try clone("t")
    #expect(tuple.contains("return ?") && !tuple.contains("arg"), Comment(rawValue: tuple))
}

@Test func onlyOneSpecializationThatDropsFormalsNamesThem() {
    let f = "M.f(Swift.Int, Swift.Int, Swift.Int) -> Swift.Int"
    func dead(_ clause: String, of original: String = f) -> Set<Int>? {
        Disassembler.deadFormals(ofSpecialization: "function signature specialization <\(clause)> of \(original)")
    }
    #expect(dead("Arg[0] = Dead") == [0])
    #expect(dead("Arg[0] = Dead, Arg[2] = Dead") == [0, 2])
    // An ownership change moves nothing and is no dead formal.
    #expect(dead("Arg[0] = Owned To Guaranteed, Arg[1] = Dead") == [1])
    #expect(dead("Arg[0] = Owned To Guaranteed") == nil)
    // An index past the formals is `self` or a capture.
    #expect(dead("Arg[3] = Dead") == nil)
    // Any other kind of clause, and a clone of a clone.
    #expect(dead("Arg[0] = Exploded") == nil)
    #expect(dead("Arg[0] = Dead", of: "function signature specialization <Arg[1] = Dead> of \(f)") == nil)
    // A tuple formal is several arguments.
    #expect(dead("Arg[0] = Dead", of: "M.g((a: Swift.Int, b: Swift.Int), Swift.Int) -> Swift.Int") == nil)
    #expect(Disassembler.deadFormals(ofSpecialization: f) == nil)
}
