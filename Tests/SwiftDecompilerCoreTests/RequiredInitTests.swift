import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F03-b. An allocating initializer is entered with the class
/// metadata in x20 and allocates from it. Nothing seeded it, so
/// `Base.__allocating_init` rendered `swift_allocObject(?, 24, 7)`. The
/// metadata is the dynamic class, `Self`: a subclass's where a subclass's
/// vtable reached this entry. requiredinit.swift states each entry's
/// true behaviour.
private let unoptimized = "libRequiredInit.dylib"
private let images = [unoptimized, "libRequiredInit.opt.dylib", "libRequiredInit.size.dylib"]

private func text(_ name: String, in path: String) async throws -> String? {
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.displayName.hasPrefix(name) }, "\(name) in \(path)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The object is allocated from `Self`, never from the declaring class by
/// name, and the new object is a separate value handed to the initializer.
@Test(arguments: images)
func anAllocatingInitializerAllocatesFromSelfIfPresent(image: String) async throws {
    guard let sub = try await text("RequiredInit.Sub.__allocating_init(", in: "Fixtures/Sample/\(image)") else { return }
    #expect(sub.hasPrefix("let r0 = swift_allocObject(Self, 24, 7)"), "\(sub)")
    #expect(!sub.contains("RequiredInit.Sub.self") && !sub.contains("type metadata"), "\(sub)")
    #expect(!sub.contains("self.") && !sub.contains("self:") || sub.contains("init(self: r0, arg0)"), "\(sub)")
    guard image == unoptimized else { return }
    #expect(sub == "let r0 = swift_allocObject(Self, 24, 7)\nreturn RequiredInit.Sub.init(self: r0, arg0)")
    #expect(try await text("RequiredInit.Base.__allocating_init(", in: "Fixtures/Sample/\(image)")
        == "let r0 = swift_allocObject(Self, 24, 7)\nreturn RequiredInit.Base.init(self: r0, arg0)")
    // The initializing entry holds an instance: no metatype there.
    let initializer = try #require(try await text("RequiredInit.Base.init(", in: "Fixtures/Sample/\(image)"))
    #expect(initializer == "self.n = arg0\nreturn self")
}

/// A struct's initializer takes a thin metatype, and a failable class
/// initializer's result is not the class: neither is given `Self`. An
/// allocating entry of no formals still has its metatype.
@Test func onlyAPlainClassAllocatorHoldsSelfIfPresent() async throws {
    guard let value = try await text("RequiredInit.Value.init(", in: "Fixtures/Sample/\(unoptimized)") else { return }
    #expect(!value.contains("Self"), "\(value)")
    // An instance method's isa is a word it loaded, not the metatype it
    // was entered with: `describe(type(of: self), k)` keeps it unknown.
    let kind = try #require(try await text("RequiredInit.Base.kind(", in: "Fixtures/Sample/\(unoptimized)"))
    #expect(kind == "return RequiredInit.describe(?, arg0)")
    // Optimized, the second call passes the isa kept across the first.
    if let twice = try await text("RequiredInit.Base.kindTwice(", in: "Fixtures/Sample/libRequiredInit.opt.dylib") {
        #expect(twice == "let r0 = RequiredInit.describe(?, arg0)\nreturn (RequiredInit.describe(?, (arg0 + 1)) * r0)")
    }
    // The same in an instance method that hands its kept isa to an
    // exploded specialization: the word stays unknown, where naming every
    // isa snapshot read `Reader.count(Self)`.
    if let combined = try await text("ThrowForward.Reader.combined(", in: "Fixtures/Sample/libThrowForward.dylib") {
        #expect(combined.contains("ThrowForward.Reader.count(?)") && !combined.contains("Self"), "\(combined)")
    }
    guard let failable = try await text("ClassInit.Pair.__allocating_init(positive:", in: "Fixtures/Sample/libClassInit.dylib")
    else { return }
    #expect(failable.hasPrefix("let r0 = swift_allocObject(?, 24, 7)"), "\(failable)")
    let bare = try #require(try await text("ClassInit.Outer.__allocating_init(", in: "Fixtures/Sample/libClassInit.dylib"))
    #expect(bare == "let r0 = swift_allocObject(Self, 32, 7)\nreturn ClassInit.Outer.init(self: r0)")
}

/// The proofs: the entry kind and result from the name, the class from
/// metadata, and x20 seeded as metadata, not an instance.
@Test func anAllocatorIsProvenByNameResultAndMetadata() {
    let classes = ClassTypeIndex(qualifiedClassNames: ["M.C", "M.Outer.Inner"])
    func selfType(_ name: String, symbol: String = "_$s1M1CCyACSicfC") -> String? {
        let function = DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0,
                                            instructions: [], source: .symbol)
        return Disassembler.classMetatypeSelfType(of: function, classTypeIndex: classes)
    }
    #expect(selfType("M.C.__allocating_init(Swift.Int) -> M.C") == "C")
    #expect(selfType("M.Outer.Inner.__allocating_init() -> M.Outer.Inner") == "Inner")
    #expect(selfType("M.S.__allocating_init(Swift.Int) -> M.S") == nil)
    #expect(selfType("M.C.__allocating_init(Swift.Int) -> Swift.Optional<M.C>") == nil)
    #expect(selfType("M.C.__allocating_init(Swift.Int) throws -> M.C") == nil)
    #expect(selfType("M.C.__allocating_init(Swift.Int) async -> M.C") == nil)
    #expect(selfType("M.C.__allocating_init(Swift.Int) -> M.Outer.Inner") == nil)
    #expect(selfType("M.C.init(Swift.Int) -> M.C") == nil)
    #expect(selfType("M.C.__allocating_init(Swift.Int) -> M.C", symbol: "_alloc") == nil)
    #expect(Disassembler.qualifiedAllocatedType("M.C.__allocating_init(Swift.Int) -> M.C") == "M.C")
    #expect(Disassembler.qualifiedAllocatedType("M.C.run(Swift.Int) -> M.C") == nil)
    // A member whose name is as long as the allocator's is not one.
    #expect(Disassembler.qualifiedAllocatedType("M.C.abcdefghijklmnopq(Swift.Int) -> M.C") == nil)

    let metatype = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x20": .selfIsaSnapshot])
    #expect(Disassembler.classMetatypeEntry(nil, selfType: "C", takesNoFormals: true) == (metatype, true))
    #expect(Disassembler.classMetatypeEntry(nil, selfType: "C", takesNoFormals: false) == (nil, false))
    #expect(Disassembler.classMetatypeEntry(nil, selfType: nil, takesNoFormals: true) == (nil, false))
    #expect(Disassembler.holdsClassMetatype(metatype))
    #expect(!Disassembler.holdsClassMetatype(.swiftValueInstance(seededRegisters: ["x20": .selfPointer])))
    #expect(!Disassembler.holdsClassMetatype(.swiftValueInstance(seededRegisters: ["x0": .selfIsaSnapshot])))
    #expect(!Disassembler.holdsClassMetatype(.swiftInstance(scalarArguments: [:])))
    #expect(!Disassembler.holdsClassMetatype(nil))
    #expect(Disassembler.dynamicSelfTypeName == "Self")
}
