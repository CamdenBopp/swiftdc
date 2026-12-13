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

/// A C++ declaration whose parameters are all integers, pointers or
/// references says how many integer registers a call passes, where it
/// also says whether there is a `this` ahead of them.
@Test func aCxxDeclarationGivesItsRegisterCountWhereEveryParameterIsOne() {
    // A free function: its parameters and nothing else.
    #expect(ItaniumName.integerArity(of: "_Z1gi") == 1)
    #expect(ItaniumName.integerArity(of: "_Z3quxiPKcRi") == 3)
    #expect(ItaniumName.integerArity(of: "_ZdlPv") == 1)
    #expect(ItaniumName.integerArity(of: "_Z10callSecondPK5BaseB") == 1)
    #expect(ItaniumName.integerArity(ofDeclaration: "f(unsigned long long, Owned&&)", symbol: "") == 2)
    // A qualified member has a `this`.
    #expect(ItaniumName.integerArity(of: "_ZNK7Counter4plusEl") == 2)
    #expect(ItaniumName.integerArity(ofDeclaration: "A::f() &", symbol: "") == 1)
    // A complete constructor or destructor has one; a base-object one
    // can also take a VTT pointer and is declined.
    #expect(ItaniumName.integerArity(of: "_ZN5OwnedD1Ev") == 1)
    #expect(ItaniumName.integerArity(of: "_ZN5BaseAD0Ev") == 1)
    #expect(ItaniumName.integerArity(of: "_ZN5OwnedC1ERKS_") == 2)
    #expect(ItaniumName.integerArity(of: "_ZN4MadeC1El") == 2)
    #expect(ItaniumName.integerArity(of: "_ZN5OwnedD2Ev") == nil)
    #expect(ItaniumName.integerArity(of: "_ZN4MadeC2El") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "Box<int>::Box(long)", symbol: "_ZN3BoxIiEC1El") == 2)
    #expect(ItaniumName.integerArity(ofDeclaration: "Box<int>::~Box()", symbol: "_ZN3BoxIiED1Ev") == 1)
    // A scope inside a template argument is not a component.
    #expect(ItaniumName.integerArity(ofDeclaration: "Box<A::B>::Box(long)", symbol: "_ZN3BoxIN1A1BEEC1El") == 2)
    // A parameter type that spells a complete constructor does not make
    // a base-object one complete, nor the reverse.
    #expect(ItaniumName.integerArity(of: "_ZN1XC2ERKN1A2C1E") == nil)
    #expect(ItaniumName.integerArity(of: "_ZN1XC1ERKN1A2C2E") == nil)
}

@Test func aCxxDeclarationThatDoesNotProveItsRegistersIsDeclined() {
    // An unqualified nested name is a static member, a namespace's
    // function or an instance method.
    #expect(ItaniumName.integerArity(of: "_ZN7Counter5twiceEl") == nil)
    #expect(ItaniumName.integerArity(of: "_ZN7Counter4bumpEl") == nil)
    // A class by value, a floating-point value, a variadic list, a
    // function pointer and a 128-bit integer are not one integer register.
    #expect(ItaniumName.integerArity(of: "_Z8useOwned5Owned") == nil)
    #expect(ItaniumName.integerArity(of: "_Z3bazd") == nil)
    #expect(ItaniumName.integerArity(of: "_Z3variz") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "run(void (*)(int), long)", symbol: "") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "wide(__int128)", symbol: "") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "two(int, double)", symbol: "") == nil)
    // A template argument's comma does not split a parameter.
    #expect(ItaniumName.integerArity(ofDeclaration: "f(Map<int, long>)", symbol: "") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "f(Map<int, long>&, int)", symbol: "") == 2)
    #expect(ItaniumName.integerArity(ofDeclaration: "ns::Map<A::B, long>::size() const", symbol: "") == 1)
    // Past the eight argument registers the rest are on the stack.
    #expect(ItaniumName.integerArity(of: "_Z5eightiiiiiiii") == 8)
    #expect(ItaniumName.integerArity(of: "_Z4nineiiiiiiiii") == nil)
    // Not a function, not a mangling, a free function with a member's
    // qualifier.
    #expect(ItaniumName.integerArity(of: "_ZTV7Counter") == nil)
    #expect(ItaniumName.integerArity(of: "_main") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "f(int) const", symbol: "") == nil)
    #expect(ItaniumName.integerArity(ofDeclaration: "A::A(int)", symbol: "") == nil)
}

/// cxxlifeuse.swift: a destructor call names the object it destroys.
/// `Owned::~Owned()` never reads `this` in its body, so the call printed
/// no argument; its declaration says it takes one. The same for a C++
/// callee the image only imports (`g(int)` in libLandingPadLoop).
@Test(arguments: ["Onone", "O"])
func aCxxDestructorCallNamesWhatItDestroysIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libCxxLifeUse.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func text(_ name: String, structured: Bool) throws -> String {
        let function = try #require(functions.first { $0.displayName.hasPrefix("CxxLifeUse.\(name)(") }, "\(name)")
        return structured ? function.renderStructured() : function.renderPseudo()
    }
    for structured in [true, false] {
        let owned = try text("owned", structured: structured)
        #expect(owned.contains(level == "O" ? "Owned::~Owned(local_28)" : "Owned::~Owned(local_20)"), "\(owned)")
        #expect(!owned.contains("Owned::~Owned()"), "\(owned)")
        let copy = try text("copyOwned", structured: structured)
        // The copy is destroyed before the original.
        let first = try #require(copy.range(of: "Owned::~Owned(local_30)"), "\(copy)")
        let second = try #require(copy.range(of: "Owned::~Owned(local_28)"), "\(copy)")
        #expect(first.lowerBound < second.lowerBound && !copy.contains("Owned::~Owned()"), "\(copy)")
        #expect(copy.contains("Owned::Owned(local_30, local_28)"), "\(copy)")
    }
}

@Test func anImportedCxxCalleeTakesItsDeclaredParametersIfPresent() async throws {
    let path = "Fixtures/Sample/libLandingPadLoop.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    // `extern void g(int); extern void h(int); extern int k(int);`
    #expect(text.contains(" g(?)") && text.contains(" h(?)") && text.contains("!k(?)"))
    #expect(!text.contains(" g()") && !text.contains(" h()") && !text.contains("k(…)"))
}

/// cxxlife.cpp: what a nontrivial copy, move and destruction do, in
/// order. The copy constructor stores into its destination and logs,
/// and never writes its source; the move constructor stores, writes -1
/// into its source, then logs; the destructor logs. The value copied is
/// a load through the source that the render does not name yet.
@Test(arguments: ["Onone", "O"])
func aCxxCopyMoveAndDestructionKeepTheirEffectsInOrderIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libCxxLifeUse.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func body(_ symbol: String) throws -> [String] {
        let function = try #require(functions.first { $0.symbol == symbol }, "\(symbol)")
        return function.renderStructured().split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
    }
    func order(_ lines: [String], _ expected: [String]) -> Bool {
        var from = lines.startIndex
        for want in expected {
            guard let at = lines[from...].firstIndex(of: want) else { return false }
            from = lines.index(after: at)
        }
        return true
    }
    let copy = try body("__ZN5OwnedC2ERKS_")
    #expect(order(copy, ["// C++: Owned::Owned(Owned const&)", "mem64[arg0] = x8", "cxxLog(1)"]), "\(copy)")
    #expect(!copy.contains { $0.hasPrefix("mem64[arg1]") }, "\(copy)")
    let move = try body("__ZN5OwnedC2EOS_")
    #expect(order(move, ["// C++: Owned::Owned(Owned&&)", "mem64[arg0] = x8", "mem64[arg1] = -1", "cxxLog(3)"]), "\(move)")
    let destroy = try body("__ZN5OwnedD2Ev")
    #expect(order(destroy, ["// C++: Owned::~Owned()", "cxxLog(2)"]), "\(destroy)")
    let construct = try body("__ZN5OwnedC2El")
    #expect(order(construct, ["mem64[arg0] = arg1", "cxxLog(0)"]), "\(construct)")
}
