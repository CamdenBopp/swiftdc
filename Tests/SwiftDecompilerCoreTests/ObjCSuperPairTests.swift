import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint #128 (F07-c): every objc_msgSendSuper and objc_msgSendSuper2
/// call rendered `[super sel]`, whatever its objc_super pair held. Only
/// clang's `super` pair (self and the owner's superref, the metaclass's in
/// a class method, through Super2) is a super send; the rest are the call.
private func superPairViews(_ level: String, _ method: String) async throws -> [String]? {
    let path = "Fixtures/Sample/libObjCSuperPair.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: method)
    }
    return [functions.map { $0.renderStructured() }.joined(separator: "\n"),
            functions.map { $0.renderPseudo() }.joined(separator: "\n")]
}

@Test(arguments: ["O0", "O2", "Os"])
func clangsSuperPairIsASuperSendIfPresent(level: String) async throws {
    // pingUp's send is a statement, testUp's a branch condition, the
    // others are values.
    for (method, send) in [("PairSub plain", "[super mark]"), ("PairSub classPlain", "[super kind]"),
                           ("PairSub pingUp", "[super ping]"), ("PairSub testUp", "[super mark]")] {
        guard let views = try await superPairViews(level, method) else { return }
        for view in views {
            #expect(view.contains(send), "\(level) \(method):\n\(view)")
        }
    }
}

@Test(arguments: ["O0", "O2", "Os"])
func anyOtherSuperPairIsNoSuperSendIfPresent(level: String) async throws {
    // legacyOwn searches from PairSub itself (45), modernGrand from
    // PairRoot (41), legacyOther sends to its argument, and pairFunction
    // has no self at all. pingOwn is a statement, testOwn a branch
    // condition, globalPair a tail send through a pair in a global.
    for method in ["legacyOwn", "modernGrand", "legacyOther:", "pairFunction", "pingOwn", "testOwn",
                   "globalPair"] {
        guard let views = try await superPairViews(level, method) else { return }
        for view in views {
            #expect(!view.contains("[super "), "\(level) \(method):\n\(view)")
            #expect(view.contains("objc_msgSendSuper"), "\(level) \(method):\n\(view)")
        }
    }
}

@Test func aSuperSendNeedsItsProof() {
    let arguments = ["sp", "@selector(mark)"]
    #expect(DisassembledFunction.MessageSend(
        callee: "objc_msgSendSuper2", arguments: arguments, provesSuper: false) == nil)
    #expect(DisassembledFunction.MessageSend(
        callee: "objc_msgSendSuper", arguments: arguments, provesSuper: false) == nil)
    #expect(DisassembledFunction.MessageSend(
        callee: "objc_msgSendSuper2", arguments: arguments, provesSuper: true)?.rendered == "[super mark]")
    #expect(DisassembledFunction.MessageSend(
        callee: "objc_msgSend", arguments: ["arg0", "@selector(mark)"], provesSuper: false)?.rendered == "[arg0 mark]")
}

/// clang's Super2 shape with one half of the pair changed by hand
/// (objc_super_pair_patched.s): `other` where self was, and AsmBase from
/// `__objc_classrefs` where AsmSub's superref was. Neither is `super`.
@Test func aSuperPairNeedsSelfAndTheOwnersSuperrefIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCSuperPairPatched.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    for method in ["otherReceiver:", "otherSlot"] {
        let functions = try await withStableDependencies {
            try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: method)
        }
        for view in [functions.map { $0.renderStructured() }.joined(separator: "\n"),
                     functions.map { $0.renderPseudo() }.joined(separator: "\n")] {
            #expect(!view.contains("super mark"), "\(method):\n\(view)")
            #expect(view.contains("objc_msgSendSuper2("), "\(method):\n\(view)")
        }
    }
    // The control: AsmBase's own superref with self is `super`.
    let base = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "baseSuper")
    }
    #expect(base.map { $0.renderStructured() }.joined().contains("[super mark]"))
}

/// Swift's `super.init()` and an @objc entry of a Swift class pass self and
/// the class's own metadata from its accessor (libObjCBridge -O):
/// `bl type metadata accessor for ObjCBridge.Bridged; stp x20, x0, [sp]`.
@Test func swiftsSuperPairIsASuperSendIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCBridge.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "Bridged.init()")
    }
    let entries = functions.map { $0.renderStructured() }
    #expect(!entries.isEmpty)
    for text in entries {
        #expect(text.contains("return [super init]"), Comment(rawValue: text))
    }
}

@Test func aSwiftClassIsOnlyItsOwnAccessorsType() {
    #expect(Disassembler.isOwnClass("M.Bridged", selfTypeName: "Bridged", member: "M.Bridged.init() -> M.Bridged"))
    #expect(Disassembler.isOwnClass("M.Bridged", selfTypeName: "M.Bridged", member: "M.Bridged.__deallocating_deinit"))
    // A same-named class of another module, a class whose name only ends
    // the same, and another class are not self's.
    #expect(!Disassembler.isOwnClass("N.Bridged", selfTypeName: "Bridged", member: "M.Bridged.init() -> M.Bridged"))
    #expect(!Disassembler.isOwnClass("M.OtherBridged", selfTypeName: "Bridged", member: "M.OtherBridged.init()"))
    #expect(!Disassembler.isOwnClass("M.Other", selfTypeName: "Bridged", member: "M.Other.init()"))
    #expect(Disassembler.swiftClassName(runtimeName: "_TtC10ObjCBridge7Bridged") == "ObjCBridge.Bridged")
    #expect(Disassembler.swiftClassName(runtimeName: "_TtCC1M5Outer5Inner") == nil)
    #expect(Disassembler.swiftClassName(runtimeName: "_TtC1M5Outer5Inner") == nil)
    #expect(Disassembler.swiftClassName(runtimeName: "_TtC1M9Short") == nil)
    #expect(Disassembler.swiftClassName(runtimeName: "SDWidget") == nil)
}

/// An @objc entry of a Swift class takes the Objective-C path, with no
/// superref: its class is the accessor's, tied by the runtime name
/// `_TtC12SlidSegments7Bridged` (slidsegments).
@Test func anObjCEntryOfASwiftClassIsASuperSendIfPresent() async throws {
    let path = "Fixtures/Sample/slidsegments"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "_TtC12SlidSegments7Bridged init]")
    }
    let text = functions.map { $0.renderStructured() }.joined(separator: "\n")
    #expect(text.contains("return [super init]"), Comment(rawValue: text))
}

/// Sprint #132 (F07-d): a class method's super pair holds the owner's
/// metaclass, an instance method's its class. libObjCSuperMeta's swapped
/// copies load the other one, so each searches the wrong method list:
/// no super send.
@Test func aClassMethodsSuperSearchesThroughTheMetaclassIfPresent() async throws {
    let path = "Fixtures/Sample/libObjCSuperMeta.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .simplified).disassemble(path: path, functionFilter: "MetaSub")
    }
    func views(_ name: String) throws -> [String] {
        let function = try #require(functions.first { $0.displayName == name }, "\(name)")
        return [function.renderStructured(), function.renderPseudo()]
    }
    for (name, send) in [("+[MetaSub viaSuper]", "[super tag] + 1"), ("-[MetaSub viaSuper]", "[super tag] + 2")] {
        for view in try views(name) { #expect(view.contains(send), "\(name):\n\(view)") }
    }
    for name in ["+[MetaSub swappedClass]", "-[MetaSub swappedInstance]"] {
        for view in try views(name) {
            #expect(!view.contains("[super"), "\(name):\n\(view)")
            #expect(view.contains("objc_msgSendSuper2("), "\(name):\n\(view)")
        }
    }
}
