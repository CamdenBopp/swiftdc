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
    // clause that binds another. Never x0: the buffer its own copy
    // witness filled (CopyResultTests).
    #expect(plain["identityAny"] == "return result")
    #expect(plain["secondOfTwo"] == "return result")
    // A superclass in the image binds its parameter too. A class-only
    // protocol is not read as a bound.
    #expect(plain["identityNode"] == "return arg0")
    #expect(plain["identityClassOnly"] == "return ?")

    // Optimized, the body is a specialization and the entry returns what
    // it hands back, retained.
    guard let optimized = try await lastStatements(in: "libClassArchetype.opt.dylib") else { return }
    for name in ["identityObject", "pick", "firstOfTwo"] {
        #expect(optimized[name]?.hasPrefix("return swift_unknownObjectRetain(function signature specialization <") == true,
                "\(name): \(optimized[name] ?? "")")
    }
    // A native class is retained with swift_retain.
    #expect(optimized["identityNode"]?.hasPrefix("return swift_retain(function signature specialization <") == true,
            "identityNode: \(optimized["identityNode"] ?? "")")
    // An indirect result is copied by a tail call: an exit, no value.
    for name in ["identityAny", "secondOfTwo"] {
        #expect(optimized[name] == "return ?", "\(name): \(optimized[name] ?? "")")
    }
    // A class-only protocol is no bound, so the retained value is not
    // claimed: the exit says a value is returned and not which.
    #expect(optimized["identityClassOnly"] == "return ?", "\(optimized["identityClassOnly"] ?? "")")
    guard let size = try await lastStatements(in: "libClassArchetype.size.dylib") else { return }
    #expect(size["pick"] == "return swift_unknownObjectRetain((arg2 ? arg0 : arg1))")
    #expect(size["identityNode"] == "return swift_retain(arg0)")
    for name in ["identityAny", "secondOfTwo"] {
        #expect(size[name] == "return ?", "\(name): \(size[name] ?? "")")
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

/// A superclass bound makes a parameter one reference too, but a
/// requirement spells a superclass and a protocol alike: only a name the
/// class index proves a class, by its qualified name, binds it. The packs
/// corpus's `sup<T: Base>(_ x: T) -> T` rendered no return while its twin
/// `obj<T: AnyObject>` read `return swift_unknownObjectRetain(arg0)`.
@Test func aSuperclassTheIndexProvesBindsItsParameter() {
    let index = ClassTypeIndex(classNames: ["Node"], qualifiedClassNames: ["M.Node"],
                               qualifiedNonClassNames: ["M.Value"])
    func bound(_ name: String) -> Set<String> { Disassembler.classBoundGenericParameters(of: name, classTypeIndex: index) }
    #expect(bound("M.f<A where A: M.Node>(A) -> A") == ["A"])
    #expect(bound("M.f<A, B where A: M.P, B: M.Node>(A, B) -> B") == ["B"])
    // A protocol, a struct, another module's type of the same simple
    // name, and a bare name.
    #expect(bound("M.f<A where A: M.ClassOnly>(A) -> A").isEmpty)
    #expect(bound("M.f<A where A: M.Value>(A) -> A").isEmpty)
    #expect(bound("M.f<A where A: N.Node>(A) -> A").isEmpty)
    #expect(bound("M.f<A where A: Node>(A) -> A").isEmpty)
    // A member type's superclass.
    #expect(bound("M.f<A where A: Swift.Sequence, A.Element: M.Node>(A) -> A.Element").isEmpty)
    #expect(Disassembler.swiftReturnRegister(of: DisassembledFunction(
        symbol: "_$s1M1fyyF", demangledName: "M.f<A where A: M.Node>(A) -> A", startAddress: 0x1000,
        instructions: [], source: .symbol), classTypeIndex: index) == .integer)
}
