import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint G02-a. A value of a type parameter bound to AnyObject is one
/// reference, returned in x0, where an unconstrained one is returned by
/// address. Every generic result was taken for the second kind, so
/// `identityObject<T: AnyObject>(_ x: T) -> T { x }` rendered `return ?`.
/// classarchetype.swift states each function's result.
private func lastStatements(in image: String) async throws -> [String: String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    var found: [String: String] = [:]
    for function in functions where function.displayName.hasPrefix("ClassArchetype.") {
        guard let open = function.displayName.firstIndex(of: "<") else { continue }
        let name = String(function.displayName[..<open].dropFirst("ClassArchetype.".count))
        let lines = function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
            .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty && !$0.hasPrefix("//") }
        found[name] = lines.last ?? ""
    }
    return found
}

@Test func aClassBoundGenericValueIsReturnedInX0IfPresent() async throws {
    guard let plain = try await lastStatements(in: "libClassArchetype.dylib") else { return }
    #expect(plain["identityObject"] == "return arg0")
    #expect(plain["pick"] == "return (!arg2 ? arg1 : arg0)")
    // Only the bound parameter of the two.
    #expect(plain["firstOfTwo"] == "return arg0")
    // By address: an unconstrained parameter, and the unbound one of a
    // clause that binds another.
    #expect(plain["identityAny"] == "return ?")
    #expect(plain["secondOfTwo"] == "return ?")
    // A superclass bound and a class-only protocol are not the
    // requirement read.
    #expect(plain["identityNode"] == "return ?")
    #expect(plain["identityClassOnly"] == "return ?")

    // Optimized, the body is a specialization and the entry returns what
    // it hands back, retained.
    guard let optimized = try await lastStatements(in: "libClassArchetype.opt.dylib") else { return }
    for name in ["identityObject", "pick", "firstOfTwo"] {
        #expect(optimized[name]?.hasPrefix("return swift_unknownObjectRetain(function signature specialization <") == true,
                "\(name): \(optimized[name] ?? "")")
    }
    for name in ["identityAny", "secondOfTwo", "identityNode", "identityClassOnly"] {
        #expect(optimized[name]?.hasPrefix("return") == false, "\(name): \(optimized[name] ?? "")")
    }
    guard let size = try await lastStatements(in: "libClassArchetype.size.dylib") else { return }
    #expect(size["pick"] == "return swift_unknownObjectRetain((arg2 ? arg0 : arg1))")
    for name in ["identityAny", "secondOfTwo", "identityNode"] {
        #expect(size[name]?.hasPrefix("return") == false, "\(name): \(size[name] ?? "")")
    }
}

@Test func onlyAnAnyObjectRequirementOnAParameterBindsIt() {
    func bound(_ name: String) -> Set<String> { Disassembler.classBoundGenericParameters(of: name) }
    #expect(bound("M.f<A where A: AnyObject>(A) -> A") == ["A"])
    #expect(bound("M.f<A, B where A: AnyObject>(A, B) -> A") == ["A"])
    #expect(bound("M.f<A, B where A: AnyObject, B: AnyObject>(A, B) -> B") == ["A", "B"])
    #expect(bound("M.f<A, B where A: M.P, B: AnyObject>(A, B) -> B") == ["B"])
    // No requirement, another requirement, and a member type's.
    #expect(bound("M.f<A>(A) -> A").isEmpty)
    #expect(bound("M.f<A where A: M.Node>(A) -> A").isEmpty)
    #expect(bound("M.f<A where A: M.ClassOnly>(A) -> A").isEmpty)
    #expect(bound("M.f<A where A: Swift.Sequence, A.Element: AnyObject>(A) -> A.Element").isEmpty)
    // Not generic, and a specialization, whose own clause comes first.
    #expect(bound("M.f(Swift.Int) -> Swift.Int").isEmpty)
    #expect(bound("function signature specialization <Return = Owned To Guaranteed> of M.f<A where A: AnyObject>(A) -> A").isEmpty)
    #expect(bound("M.plain").isEmpty)
}

/// The return register, from the signature alone: a body that reads x8
/// would decline on its own, and these have none.
@Test func onlyTheBoundParameterItselfIsReturnedInX0() {
    func register(_ name: String) -> Disassembler.SwiftReturnRegister? {
        Disassembler.swiftReturnRegister(of: DisassembledFunction(
            symbol: "_$s1M1fyyF", demangledName: name, startAddress: 0x1000, instructions: [], source: .symbol))
    }
    #expect(register("M.f<A where A: AnyObject>(A) -> A") == .integer)
    #expect(register("M.f<A, B where A: AnyObject>(A, B) -> A") == .integer)
    // The other parameter of the same clause, and an unconstrained one.
    #expect(register("M.f<A, B where A: AnyObject>(A, B) -> B") == nil)
    #expect(register("M.f<A>(A) -> A") == nil)
    #expect(register("M.f<A where A: M.Node>(A) -> A") == nil)
}
