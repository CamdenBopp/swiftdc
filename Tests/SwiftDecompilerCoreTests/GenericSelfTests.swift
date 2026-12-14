import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint G01-d. A struct that stores a value of its type parameter is
/// address-only: `self` arrives by address, and the struct's own metadata
/// follows the formals as the source of its parameters. Unseeded,
/// `Holder<T>.replace(_ x: T)` assigned through an unnamed
/// `indirect_jump(?)`: T's metadata is two words into that register's
/// metadata. genericself.swift states each method's registers, and the
/// LLVM signatures agree (`(ptr %x, ptr %"Holder<T>", ptr swiftself)`).
private let images = ["libGenericSelf.dylib", "libGenericSelf.opt.dylib", "libGenericSelf.size.dylib"]

/// The register an entry seeded as Self's metadata, for the one function
/// whose lab header contains `name`.
private func selfMetadataRegister(_ name: String, in image: String) async throws -> String?? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let report = try await withStableDependencies { try await LabReport.report(path: path, function: name) }
    let lines = report.components(separatedBy: "\n")
    let entries = lines.indices.filter { lines[$0].hasPrefix("  entry") && $0 > 0 && !lines[$0 - 1].hasPrefix("merged ") }
    let entry = try #require(entries.first.map { lines[$0] }, "\(name) in \(image)")
    let seeded = entry.matches(of: #/(x[0-9]+)=generic-metadata\(parameter: Self\)/#).map { String($0.output.1) }
    try #require(seeded.count <= 1, "\(image) \(entry)")
    return .some(seeded.first)
}

@Test(arguments: images)
func aGenericStructsMethodReceivesItsMetadataAfterItsFormalsIfPresent(image: String) async throws {
    let expected: [(name: String, register: String?)] = [
        ("GenericSelf.Holder.replace(", "x1"),
        // The result is indirect, in x8: the metadata is the first register.
        ("GenericSelf.Holder.peek(", "x0"),
        ("GenericSelf.Holder.bump(", "x1"),
        ("GenericSelf.Holder.bumpStore(", "x2"),
        // A float formal takes no general register.
        ("GenericSelf.Holder.scaled(", "x1"),
        // An unconstrained extension is the struct's own context.
        ("GenericSelf.Holder.viaExtension(", "x0"),
        // A constrained extension: the formal's address in x0, Self in x1,
        // then its Equatable table in x2 (sprint #130).
        (">.same(", "x1"),
        ("GenericSelf.Pair.first(", "x0"),
        ("GenericSelf.Pair.second(", "x0"),
        // A generic signature of its own, a throwing method, a struct that
        // stores no value of its parameter, a class bound, a conformance
        // requirement, and a class.
        ("GenericSelf.Holder.mapped<", nil), ("GenericSelf.Holder.tryReplace(", nil),
        ("GenericSelf.Tagged.size(", nil), ("GenericSelf.Bound.replace(", nil), ("GenericSelf.Keyed.hash(", nil),
        ("GenericSelf.Cell.get(", nil),
        // Two structs that share a simple name.
        ("GenericSelf.Left.Slot.get(", nil), ("GenericSelf.Right.Slot.get(", nil),
    ]
    for (name, register) in expected {
        guard let seeded = try await selfMetadataRegister(name, in: image) else { return }
        #expect(seeded == register, "\(image) \(name)")
    }
}

/// What the seed is for: a parameter's metadata is read out of Self's, and
/// the copy or assignment through its value witnesses is named.
@Test func aStoredParameterIsCopiedThroughItsOwnWitnessesIfPresent() async throws {
    // -Osize, and -O for the getters, merge these bodies.
    for image in images.dropLast() {
        let path = "Fixtures/Sample/\(image)"
        guard FileManager.default.fileExists(atPath: path) else { return }
        let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
        func body(_ name: String) throws -> String {
            try #require(functions.first { $0.displayName.hasPrefix(name) }, "\(name) in \(image)").renderStructured()
        }
        for name in ["GenericSelf.Holder.replace(", "GenericSelf.Holder.bumpStore(", "GenericSelf.Holder.scaled("] {
            #expect(try body(name).contains("assignWithCopy value witness for A(self, "), "\(image) \(name)")
        }
        // The second parameter's metadata is a word further in. -O merges
        // this body with another getter's.
        let second = try body("GenericSelf.Pair.second(")
        #expect(!second.contains(" value witness for A("), "\(image): \(second)")
        if image == "libGenericSelf.dylib" {
            #expect(second.contains("initializeWithCopy value witness for B(&result, "), "\(image): \(second)")
            #expect(try body("GenericSelf.Holder.peek(").contains("initializeWithCopy value witness for A(&result, self)"))
            #expect(try body("GenericSelf.Pair.first(").contains("initializeWithCopy value witness for A(&result, self)"))
        }
        for name in ["GenericSelf.Holder.tryReplace(", "GenericSelf.Bound.replace("] {
            #expect(try !body(name).contains(" value witness for A("), "\(image) \(name)")
        }
    }
}

@Test func theSelfMetadataRegisterNeedsAnAddressOnlyStructsOwnPlainMethod() {
    func map(_ name: String, _ fields: [(String, String)], isStruct: Bool = true) -> FieldMap {
        var map = FieldMap(typeName: name, instanceSize: 0, fields: [])
            .withFieldTypeNames(Dictionary(uniqueKeysWithValues: fields))
        map.isGeneric = true
        map.isStruct = isStruct
        return map
    }
    let maps = Dictionary(uniqueKeysWithValues: [
        map("GenericSelf.Holder", [("t", "A")]),
        map("GenericSelf.Pair", [("a", "A"), ("b", "B")]),
        map("GenericSelf.Tagged", [("n", "Swift.Int")]),
        map("GenericSelf.Cell", [("t", "A")], isStruct: false),
        map("GenericSelf.Sole", [("t", "A")]),
    ].map { ($0.typeName, $0) })
    let index = VTableIndex(valueGenericArguments: ["Holder": 1, "Pair": 2, "Tagged": 1, "Cell": 1])
    func register(_ symbol: String, _ name: String, _ type: String?) -> [String: String] {
        let function = DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0x1000,
                                            instructions: [], source: .symbol)
        return Disassembler.selfMetadataRegister(of: function, selfType: type, vtableIndex: index,
                                                 enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(),
                                                 fieldMaps: maps)
    }
    #expect(register("_$s11GenericSelf6HolderV7replaceyyxF", "GenericSelf.Holder.replace(A) -> ()", "Holder") == ["x1": "Self"])
    #expect(register("_$s11GenericSelf6HolderV4peekxyF", "GenericSelf.Holder.peek() -> A", "Holder") == ["x0": "Self"])
    #expect(register("_$s11GenericSelf6HolderV9bumpStoreyS2i_xtF", "GenericSelf.Holder.bumpStore(Swift.Int, A) -> Swift.Int", "Holder") == ["x2": "Self"])
    #expect(register("_$s11GenericSelf6HolderV6scaledyS2d_xtF", "GenericSelf.Holder.scaled(Swift.Double, A) -> Swift.Double", "Holder") == ["x1": "Self"])
    #expect(register("_$s11GenericSelf4PairV6secondq_yF", "GenericSelf.Pair.second() -> B", "Pair") == ["x0": "Self"])
    // No self type, a struct that stores no value of its parameter, a
    // class, and a struct the index does not know.
    #expect(register("_$s11GenericSelf6HolderV7replaceyyxF", "GenericSelf.Holder.replace(A) -> ()", nil).isEmpty)
    #expect(register("_$s11GenericSelf6TaggedV4sizeSiyF", "GenericSelf.Tagged.size() -> Swift.Int", "Tagged").isEmpty)
    #expect(register("_$s11GenericSelf4CellC3getxyF", "GenericSelf.Cell.get() -> A", "Cell").isEmpty)
    #expect(Disassembler.selfMetadataRegister(
        of: DisassembledFunction(symbol: "_$s11GenericSelf6HolderV7replaceyyxF", demangledName: "GenericSelf.Holder.replace(A) -> ()",
                                 startAddress: 0x1000, instructions: [], source: .symbol),
        selfType: "Holder", vtableIndex: VTableIndex(), enumCaseIndex: EnumCaseIndex(), classTypeIndex: ClassTypeIndex(),
        fieldMaps: maps).isEmpty)
    // A formal that is neither a parameter's value nor a scalar, and eight
    // integer formals, which leave no register.
    #expect(register("_$s11GenericSelf6HolderV7replaceyyxF", "GenericSelf.Holder.replace(Swift.String) -> ()", "Holder").isEmpty)
    let eight = Array(repeating: "Swift.Int", count: 8).joined(separator: ", ")
    #expect(register("_$s11GenericSelf6HolderV7replaceyyxF", "GenericSelf.Holder.replace(\(eight)) -> ()", "Holder").isEmpty)

    // The symbol: a member of the struct or an extension of it, with no
    // generic signature of its own, that does not throw.
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_$s11GenericSelf6HolderV7replaceyyxF") == [])
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_$s11GenericSelf6HolderV12viaExtensionxyF") == [])
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_$s11GenericSelf6HolderV6mappedySiqd__lF") == nil)
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_$s11GenericSelf6HolderV10tryReplaceyyxKF") == nil)
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_$s11GenericSelf6HolderVAASQRzlE4sameySbxF")
        == ["Swift.Equatable"])
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_$s11GenericSelf4CellC3getxyF") == nil)
    #expect(Disassembler.plainStructMethodProtocols(symbol: "_main") == nil)

    // A struct's generic arguments start two words into its metadata.
    #expect(index.valueGenericParameters(type: "Holder") == [16: "A"])
    #expect(index.valueGenericParameters(type: "Pair") == [16: "A", 24: "B"])
    #expect(index.valueGenericParameters(type: "Missing") == nil)
}

/// `ldr x0, [x1, #offset]; ret`, with x1 seeded as some metadata.
@Test func onlyALoadThroughSelfsMetadataIsAParametersMetadata() throws {
    let engine = try #require(CapstoneEngine())
    func exit(load: UInt32, seeded: String) -> AbstractValue? {
        let bytes = Data([load, 0xd65f03c0].flatMap { word in (0 ..< 4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
        let instructions = engine.disassemble(bytes, address: 0x1000).map {
            Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                        branchTarget: $0.branchTarget, detail: $0.detail, callee: .kept(nil))
        }
        let function = DisassembledFunction(symbol: "method", demangledName: nil, startAddress: 0x1000,
                                            instructions: instructions, source: .address)
        var tracer = ValueTracer()
        tracer.selfMetadataArguments = [16: "A", 24: "B"]
        return tracer.analyze(function, entry: .swiftInstance(scalarArguments: [:], genericMetadata: ["x1": seeded]))
            .exitValues[0x1004]
    }
    let atSixteen: UInt32 = 0xf9400820, atTwentyFour: UInt32 = 0xf9400c20, atThirtyTwo: UInt32 = 0xf9401020
    #expect(exit(load: atSixteen, seeded: "Self") == .genericMetadata("A"))
    #expect(exit(load: atTwentyFour, seeded: "Self") == .genericMetadata("B"))
    // Past the parameters, and through metadata that is not Self's.
    #expect(exit(load: atThirtyTwo, seeded: "Self") != .genericMetadata("A"))
    #expect(exit(load: atThirtyTwo, seeded: "Self") != .genericMetadata("B"))
    #expect(exit(load: atSixteen, seeded: "A") != .genericMetadata("A"))
}
