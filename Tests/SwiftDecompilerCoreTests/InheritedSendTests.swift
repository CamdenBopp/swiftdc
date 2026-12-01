import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F05-b. A send's arguments are passed as the declaration the
/// compiler found says, and for an inherited selector that declaration is
/// a superclass's. The signature was looked for on the receiver's own
/// class alone, so `[self take:2.5 tail:17]` in a subclass of the class
/// that declares `take:(double) tail:(long)` rendered `[self take:?
/// tail:?]`. inheritedsend.m states each send.
@Test func aSendOfAnInheritedSelectorTakesItsSuperclassesDeclarationIfPresent() async throws {
    let path = "Fixtures/Sample/libInheritedSend.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func body(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == name }, Comment(rawValue: name)).renderStructured()
    }
    // One level up, the class side, two levels up, and a typed ivar.
    #expect(try body("-[ISSub run]").contains("[self take:2.5 tail:17]"))
    #expect(try body("+[ISSub classRun]").contains("[self classTake:3.5 tail:19]"))
    #expect(try body("-[ISLeaf leafRun]").contains("[self take:4.5 tail:23]"))
    #expect(try body("-[ISHolder holderRun]").contains("[self->_sub take:5.5 tail:29]"))
    // A class with no declaring ancestor, and an instance send of a
    // selector only the class side declares.
    #expect(try body("-[ISOther otherRun]").contains("[self take:? tail:?]"))
    #expect(try body("-[ISSide sideRun]").contains("[self classTake:? tail:?]"))
}

/// The lookup on its own.
@Test func aSignatureIsInheritedOnlyThroughTheReceiversOwnAncestry() {
    func method(_ className: String, _ selector: String, _ encoding: String, isClass: Bool = false) -> ObjCMethodBinding {
        ObjCMethodBinding(className: className, categoryName: nil, selector: selector, typeEncoding: encoding,
                          isClassMethod: isClass, signature: "")
    }
    let doubleLong = "v32@0:8d16q24", longLong = "v32@0:8q16q24"
    var index = ObjCMetadataIndex(methods: [
        0x1000: [method("Base", "take:tail:", doubleLong)],
        0x2000: [method("Base", "classTake:tail:", doubleLong, isClass: true)],
        0x3000: [method("Split", "mix:with:", doubleLong)],
        0x4000: [method("SplitSub", "mix:with:", longLong)],
    ], fieldMaps: [:])
    index.superclasses = [
        "Sub": "Base", "Leaf": "Sub", "Base": "NSObject", "Other": "NSObject", "Foreign": "ExternalBase",
        "LoopA": "LoopB", "LoopB": "LoopA", "SplitSub": "Split", "SplitLeaf": "SplitSub",
    ]
    func known(_ selector: String, _ className: String, isClass: Bool = false) -> [String]? {
        if case .known(_, let types) = index.outgoingSignature(selector: selector, className: className, isClassMethod: isClass) {
            return types
        }
        return nil
    }
    let own = known("take:tail:", "Base")
    #expect(own?.count == 2)
    #expect(known("take:tail:", "Sub") == own)
    #expect(known("take:tail:", "Leaf") == own)
    #expect(known("classTake:tail:", "Leaf", isClass: true)?.count == 2)
    // No declaring ancestor, an ancestor in another image, and a cycle.
    for name in ["Other", "Foreign", "Unknown", "LoopA"] {
        #expect(index.outgoingSignature(selector: "take:tail:", className: name, isClassMethod: false) == .unavailable, "\(name)")
    }
    // The other side of the class.
    #expect(index.outgoingSignature(selector: "take:tail:", className: "Sub", isClassMethod: true) == .unavailable)
    #expect(index.outgoingSignature(selector: "classTake:tail:", className: "Sub", isClassMethod: false) == .unavailable)
    // An override that disagrees on the argument ABI declines, inherited
    // or not.
    #expect(index.outgoingSignature(selector: "mix:with:", className: "SplitLeaf", isClassMethod: false) == .declined)
    #expect(index.outgoingSignature(selector: "mix:with:", className: "Split", isClassMethod: false) == .declined)
}
