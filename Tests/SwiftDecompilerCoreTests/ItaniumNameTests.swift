import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A C++ callee is called by its declaration's name, from the C++
/// runtime's own demangler. Only where the declaration is a plain
/// function name and its parameters: anything else keeps its symbol.
@Test func aCxxSymbolIsCalledByItsDeclarationsName() {
    #expect(ItaniumName.declaration(of: "_ZNK7Counter4plusEl") == "Counter::plus(long) const")
    #expect(ItaniumName.callName(of: "_ZNK7Counter4plusEl") == "Counter::plus")
    #expect(ItaniumName.callName(of: "_ZN7Counter5twiceEl") == "Counter::twice")
    #expect(ItaniumName.callName(of: "_Z9freeTwicel") == "freeTwice")
    // An operator's name has a space or its own parentheses.
    #expect(ItaniumName.callName(of: "_Znwm") == "operator new")
    #expect(ItaniumName.callName(ofDeclaration: "Fn::operator()(int) const") == "Fn::operator()")
    #expect(ItaniumName.callName(ofDeclaration: "Box::operator bool() const") == "Box::operator bool")
    // Qualifiers after the parameters, in any number.
    #expect(ItaniumName.callName(ofDeclaration: "A::f(int) const volatile &&") == "A::f")
    #expect(ItaniumName.callName(ofDeclaration: "A::f(int) &") == "A::f")
    // A parameter that is a function pointer, and a template argument
    // with a space: the parameter list is the last group, and a space
    // inside brackets is part of the name.
    #expect(ItaniumName.callName(ofDeclaration: "run(void (*)(int), long)") == "run")
    #expect(ItaniumName.callName(ofDeclaration: "Map<unsigned long>::size() const") == "Map<unsigned long>::size")
    #expect(ItaniumName.callName(ofDeclaration: "(anonymous namespace)::helper(int)") == "(anonymous namespace)::helper")
}

@Test func aCxxNameThatIsNoPlainFunctionKeepsItsSymbol() {
    // Not Itanium-mangled, or not a mangling.
    #expect(ItaniumName.declaration(of: "_main") == nil)
    #expect(ItaniumName.callName(of: "swift_retain") == nil)
    #expect(ItaniumName.declaration(of: "_Zbad") == nil)
    #expect(ItaniumName.callName(of: "_Zbad") == nil)
    // A special name, a variable, and a template function, whose
    // demangling leads with its return type.
    #expect(ItaniumName.callName(ofDeclaration: "vtable for Counter") == nil)
    #expect(ItaniumName.callName(ofDeclaration: "non-virtual thunk to Counter::plus(long) const") == nil)
    #expect(ItaniumName.callName(ofDeclaration: "Counter::shared") == nil)
    #expect(ItaniumName.callName(ofDeclaration: "int twice<int>(int)") == nil)
    #expect(ItaniumName.callName(ofDeclaration: "f(int") == nil)
    #expect(ItaniumName.callName(ofDeclaration: "(int)") == nil)
    // An operator spelled with a bracket is not told from a template's.
    #expect(ItaniumName.callName(ofDeclaration: "A::operator<(A const&) const") == nil)
    #expect(ItaniumName.callName(ofDeclaration: "A::operator->() const") == nil)
    // The Swift path is untouched.
    #expect(DisassembledFunction.strippedCallee("M.f(Swift.Int) -> Swift.Int") == "M.f")
    #expect(DisassembledFunction.strippedCallee("_ZNK7Counter4plusEl") == "Counter::plus")
    #expect(DisassembledFunction.strippedCallee("_Zbad") == "_Zbad")
}

/// cxxmemberuse.swift: Swift calls of a C++ member, a mutating member, a
/// static member and a free function. The arguments stay positional and
/// are the ones the analysis had for the symbol; no receiver is implied.
@Test(arguments: ["Onone", "O"])
func aSwiftCallOfACxxFunctionNamesItIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libCxxMemberUse.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String, structured: Bool = true) throws -> String {
        let function = try #require(functions.first { $0.displayName.hasPrefix("CxxMemberUse.\(name)(") }, "\(name)")
        return structured ? function.renderStructured() : function.renderPseudo()
    }
    // A C++ function's own header keeps its symbol and says what it
    // declares, in every view; a Swift function has no such note.
    let plus = try #require(functions.first { $0.symbol == "__ZNK7Counter4plusEl" })
    for view in [plus.render(), plus.renderPseudo(), plus.renderStructured()] {
        #expect(view.contains("__ZNK7Counter4plusEl") && view.contains("// C++: Counter::plus(long) const"), "\(view)")
    }
    #expect(plus.headerNoteLines() == ["// C++: Counter::plus(long) const"])
    let swiftCaller = try #require(functions.first { $0.displayName.hasPrefix("CxxMemberUse.callFree(") })
    #expect(swiftCaller.cxxDeclarationLine() == nil && !swiftCaller.renderStructured().contains("// C++"))
    for structured in [true, false] {
        let member = try text("callMember", structured: structured)
        #expect(member.contains("Counter::plus(") && !member.contains("_ZNK7Counter4plusEl"), "\(member)")
        let mutating = try text("callMutating", structured: structured)
        #expect(mutating.contains("Counter::bump(arg0, arg1)"), "\(mutating)")
        let staticCall = try text("callStatic", structured: structured)
        #expect(staticCall.contains("Counter::twice(arg0)"), "\(staticCall)")
        let free = try text("callFree", structured: structured)
        #expect(free.contains("freeTwice(arg0)") && !free.contains("self"), "\(free)")
    }
}
