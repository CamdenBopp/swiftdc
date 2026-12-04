import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint F01-c. A class's `static`/`class` method receives the class's
/// metadata in x20 and calls other class methods through its vtable slots
/// (`ldr x8, [x20, #slot]; blr x8`). x20 was unseeded there, so each such
/// call was `/* unresolved call */ indirect_call(?, …)`. A struct's
/// metatype is thin and takes no register. classmetatype.swift states the
/// true behaviour.
private let unoptimized = "libClassMetatype.dylib"
private let images = [unoptimized, "libClassMetatype.opt.dylib", "libClassMetatype.size.dylib"]

private func functions(in image: String) async throws -> [DisassembledFunction]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    return try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
}

private func body(_ name: String, in functions: [DisassembledFunction]) throws -> String {
    let function = try #require(functions.first { $0.displayName.hasPrefix("static ClassMetatype.\(name)(") }, "\(name)")
    return function.renderStructured().components(separatedBy: "\n").dropFirst().dropLast()
        .map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: "\n")
}

/// The dispatch is named from the class's own vtable, on the receiver.
@Test(arguments: images)
func aClassMethodDispatchesThroughItsMetadataIfPresent(image: String) async throws {
    guard let functions = try await functions(in: image) else { return }
    let twice = try body("Base.twice", in: functions)
    let mixed = try body("Base.mixed", in: functions)
    #expect(!twice.contains("unresolved") && !mixed.contains("unresolved"), "\(twice)\n\(mixed)")
    #expect(mixed.contains("self.scale(arg0, 7)") && mixed.contains("self.tag(arg0)"), "\(mixed)")
    switch image {
    case unoptimized:
        #expect(twice == "let r0 = self.tag(arg0)\nreturn (r0 + self.tag((arg0 + 5)))")
        #expect(mixed == "let r0 = self.scale(arg0, 7)\nreturn (r0 - self.tag(arg0))")
    case "libClassMetatype.opt.dylib":
        #expect(twice == "let r0 = self.tag(arg0)\nreturn (self.tag((arg0 + 5)) + r0)")
    default:
        #expect(twice.hasPrefix("self.tag(arg0)"), "\(twice)")
    }
    // A generic class's method has the same receiver.
    #expect(try body("Box.twice", in: functions).contains("self.tag(arg0)"))
}

/// A struct's static method takes no receiver, and an async class method
/// or one with a field-passed formal is left as it was.
@Test(arguments: images)
func aThinMetatypeAndAnAsyncClassMethodAreNotSeededIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    func entry(_ name: String) async throws -> String {
        let text = try await withStableDependencies { try await LabReport.report(path: path, function: name) }
        let lines = text.components(separatedBy: "\n")
        let at = try #require(lines.firstIndex { $0.hasPrefix("static ClassMetatype.\(name)(") }, "\(name)")
        return lines[at + 1].trimmingCharacters(in: .whitespaces)
    }
    #expect(try await entry("Base.twice") == "entry  swift-value-instance  self: Base  seeds: x0=arg0 x20=self-isa-snapshot")
    let plain = try await entry("Plain.twice")
    #expect(plain.hasPrefix("entry  swift-function") && !plain.contains("x20") && !plain.contains("self:"), "\(plain)")
    let later = try await entry("Base.later")
    #expect(!later.contains("x20=self") && !later.contains("self: Base"), "\(later)")
    // A field-passed formal keeps its own convention, and no receiver type
    // is named where none was seeded.
    let weigh = try await entry("Base.weigh")
    #expect(weigh.hasPrefix("entry  swift-function") && !weigh.contains("self:") && !weigh.contains("x20"), "\(weigh)")
}

/// The decisions themselves.
@Test func onlyAClassesStaticMethodWithScalarFormalsTakesTheMetadataReceiver() {
    func function(_ symbol: String, _ name: String) -> DisassembledFunction {
        DisassembledFunction(symbol: symbol, demangledName: name, startAddress: 0, instructions: [], source: .symbol)
    }
    let classes = ClassTypeIndex(qualifiedClassNames: ["M.Base"])
    let method = function("_$s1M4BaseC3tagyS2iFZ", "static M.Base.tag(Swift.Int) -> Swift.Int")
    #expect(Disassembler.classMetatypeSelfType(of: method, classTypeIndex: classes) == "Base")
    // Not a class by metadata: a struct's metatype is thin.
    #expect(Disassembler.classMetatypeSelfType(of: method, classTypeIndex: ClassTypeIndex()) == nil)
    // An instance method: x20 is the instance, another rule's.
    let instance = function("_$s1M4BaseC3tagyS2iF", "M.Base.tag(Swift.Int) -> Swift.Int")
    #expect(Disassembler.classMetatypeSelfType(of: instance, classTypeIndex: classes) == nil)
    // A name that is not a mangled Swift symbol's.
    let spoof = function("_static_tag", "static M.Base.tag(Swift.Int) -> Swift.Int")
    #expect(Disassembler.classMetatypeSelfType(of: spoof, classTypeIndex: classes) == nil)

    let plain = MethodEntryConvention.swiftFunction(scalarArguments: ["x0": 0])
    let seeded = MethodEntryConvention.swiftValueInstance(seededRegisters: ["x0": .argument(0), "x20": .selfIsaSnapshot])
    #expect(Disassembler.classMetatypeEntry(plain, selfType: "Base") == (seeded, true))
    #expect(Disassembler.classMetatypeEntry(plain, selfType: nil) == (plain, false))
    #expect(Disassembler.classMetatypeEntry(nil, selfType: "Base") == (nil, false))
    for other in [MethodEntryConvention.swiftFunction(scalarArguments: [:], genericMetadata: ["x1": "A"]),
                  .swiftFunction(scalarArguments: [:], genericWitnessTables: ["x2": 0]),
                  .swiftFunction(scalarArguments: [:], existentialTables: ["x1": 0]),
                  .swiftFunction(scalarArguments: [:], argumentFields: ["v0": [0, 0]])] {
        #expect(Disassembler.classMetatypeEntry(other, selfType: "Base") == (other, false))
    }
}

/// A metatype slot names its method only while x20 still holds the
/// metatype the slot was read from: `ldr x8, [x20, #0x58]; mov x20, x0;
/// blr x8` passes something else, so the call is not `self.tag`. The body
/// stands in for `Base.twice`'s, so its own metatype binding applies.
@Test func aMetatypeSlotCalledWithAnotherReceiverIsNotNamedIfPresent() async throws {
    let path = "Fixtures/Sample/\(unoptimized)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    try await withStableDependencies {
        let listed = try await Disassembler().disassemble(path: path)
        let image = try BinaryLoader.load(path: path)
        let engine = try #require(CapstoneEngine())
        let twice = try #require(listed.first { $0.displayName.hasPrefix("static ClassMetatype.Base.twice(") })
        let names = Dictionary(listed.map { ($0.startAddress, $0.displayName) }, uniquingKeysWith: { first, _ in first })
        let resolver = Disassembler.ReferenceResolver(names: names, stringRanges: [], machO: image, demangleSymbol: { _ in nil })
        let context = Disassembler.PerFunctionContext(resolver: resolver, swiftTargets: Set(names.keys),
            objcIndex: ObjCMetadataIndex(methods: [:], fieldMaps: [:]), fieldMaps: [:],
            selfIndex: SelfTypeIndex.build(in: image), vtableIndex: VTableIndex.build(in: image), enumCaseIndex: EnumCaseIndex(),
            payloadEnumIndex: PayloadEnumCaseIndex(), classTypeIndex: ClassTypeIndex.build(in: image),
            classParameterFields: ClassParameterFieldIndex(), asyncIndex: .empty, asyncChainSlots: [:])
        func render(replacingReceiver: Bool) -> String {
            let words: [UInt32] = [
                0xa9bf_7bfd,                                   // stp x29, x30, [sp, #-16]!
                0x9100_03fd,                                   // mov x29, sp
                0xf940_2e88,                                   // ldr x8, [x20, #0x58]
                replacingReceiver ? 0xaa00_03f4 : 0xd503_201f, // mov x20, x0 | nop
                0xd63f_0100,                                   // blr x8
                0xa8c1_7bfd,                                   // ldp x29, x30, [sp], #16
                0xd65f_03c0,                                   // ret
            ]
            let bytes = Data(words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> ($0 * 8)) } })
            let instructions = engine.disassemble(bytes, address: twice.startAddress).map {
                Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail, callee: .kept(nil))
            }
            let function = DisassembledFunction(symbol: twice.symbol, demangledName: twice.demangledName,
                startAddress: twice.startAddress, instructions: instructions, source: .symbol)
            return Disassembler().analyzeFunction(function, context: context).renderStructured()
        }
        let kept = render(replacingReceiver: false)
        #expect(kept.contains("self.tag(arg0)"), Comment(rawValue: kept))
        let replaced = render(replacingReceiver: true)
        #expect(!replaced.contains(".tag("), Comment(rawValue: replaced))
        #expect(replaced.contains("unresolved call"), Comment(rawValue: replaced))
    }
}
