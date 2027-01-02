import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The word at self + 0 is an isa only in a class instance. A struct held
/// by address has a stored field there, and the vtable index is keyed by
/// simple name, which a struct can share with a class
/// (structnamesake.swift). `struct Node { var kind: Other.Type }` beside
/// the class `NS.Node` called `kind.make()` through Other's vtable and
/// read `return self.alpha(self: self.kind)`, NS.Node's slot;
/// `struct Item { var box: Wide }` beside `NS2.Item` returned the Int at
/// +0x50 of its box as `(StructNamesake.NS2.Item.__allocating_init() ->
/// StructNamesake.NS2.Item + 1)`.

private let kinds = ClassTypeIndex(
    classNames: ["Other", "Wide"],
    qualifiedClassNames: ["M.NS.Node", "M.Other", "M.Wide", "M.NS2.Item"],
    qualifiedNonClassNames: ["M.Node", "M.Item", "M.NS", "M.NS2"])

private func withIsa(_ selfType: String?, member: String?, vtable: Bool = false) -> String? {
    Disassembler.selfTypeWithIsa(selfType, isVTableEntry: vtable, memberName: member, classTypeIndex: kinds)
}

@Test func aStructsSelfHasNoIsa() {
    #expect(withIsa("Node", member: "M.Node.go() -> Swift.Int") == nil)
    #expect(withIsa("Item", member: "M.Item.peek() -> Swift.Int") == nil)
    // A type nothing proves a class is not read as one.
    #expect(withIsa("Ghost", member: "M.Ghost.run() -> ()") == nil)
    #expect(withIsa(nil, member: "M.NS.Node.alpha() -> Swift.Int") == nil)
}

@Test func aClassInstanceMembersSelfKeepsItsIsa() {
    // The same simple name, and a class by its qualified one.
    #expect(withIsa("Node", member: "M.NS.Node.viaFinal() -> Swift.Int") == "Node")
    #expect(withIsa("Item", member: "M.NS2.Item.gamma() -> Swift.Int") == "Item")
    #expect(withIsa("Wide", member: "M.Wide.w8.getter : Swift.Int") == "Wide")
}

@Test func aVTableEntrysSelfKeepsItsIsaWhateverItsLabelParsesTo() {
    // Stripped, an accessor's label has no property component, so its
    // name parses to the enum around the class.
    #expect(withIsa("Node", member: "M.NS.Node.getter") == nil)
    #expect(withIsa("Node", member: "M.NS.Node.getter", vtable: true) == "Node")
}

@Test func aSelfTypeFromANameThatIsNoInstanceMembersIsKept() {
    // A class method's metatype and an initializer's object come from
    // sources that admit only a class.
    #expect(withIsa("Other", member: "static M.Other.make() -> Swift.Int") == "Other")
    #expect(withIsa("Ghost", member: "static M.Ghost.make() -> Swift.Int") == "Ghost")
    #expect(withIsa("Ghost", member: nil) == "Ghost")
}

@Test func aStructsFirstWordIsNotReadAsAnIsaIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libStructNamesake.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("StructNamesake.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // `ldr x9, [x8, #0x58]; blr x9` with x8 the field `kind`: a
            // slot of Other's vtable, which nothing here names.
            for name in ["Node.go()", "Node.look()"] {
                let text = try body(name, flat: flat)
                #expect(!text.contains("alpha") && !text.contains("NS.Node"), Comment(rawValue: text))
                #expect(text.contains("unresolved call"), Comment(rawValue: text))
            }
            let go = try body("Node.go()", flat: flat)
            #expect(go.contains("self.p0 += 1"), Comment(rawValue: go))
            // `ldr x8, [x19, #0x50]` with x19 the field `box`: a stored
            // Int of the Wide object.
            let peek = try body("Item.peek()", flat: flat)
            #expect(!peek.contains("__allocating_init") && !peek.contains("NS2"), Comment(rawValue: peek))
            #expect(peek.contains("self.p0 += 1"), Comment(rawValue: peek))
            #expect(peek.contains("return (? + 1)"), Comment(rawValue: peek))
            // A struct in registers read nothing through a slot before.
            let read = try body("Pair.read()", flat: flat)
            #expect(!read.contains("NS3") && !read.contains("delta"), Comment(rawValue: read))
            // A class instance's own dispatch is named as it was.
            let control = try body("NS.Node.callBeta()", flat: flat)
            #expect(control.contains("return self.beta()"), Comment(rawValue: control))
            // So is one from a class instance member that is no vtable
            // slot: its type is a class by metadata. At -O and -Osize the
            // body is a branch to callBeta.
            let final = try body("NS.Node.viaFinal()", flat: flat)
            #expect(
                final.contains(level == "Onone" ? "return self.beta()" : "return StructNamesake.NS.Node.callBeta(self: self)"),
                Comment(rawValue: final))
        }
    }
}
