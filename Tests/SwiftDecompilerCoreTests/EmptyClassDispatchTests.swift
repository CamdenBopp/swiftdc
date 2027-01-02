import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call through a vtable slot of a class parameter is named by the slot
/// whether or not the class has a stored property. A parameter's class was
/// kept only with a field map, so `callEmpty(_ b: Empty, …) { b.work(x) }`
/// read `indirect_call(?)` while the same call over `Stored` was named
/// (emptyclassdispatch.swift; found by the sprint #179 agent). The library
/// evolution build, whose classes the runtime lays out, still declines.
@Test(arguments: ["Onone", "O"])
func aVTableCallThroughAFieldlessClassParameterIsNamedIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libEmptyClassDispatch.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("EmptyClass.\(name)(") }, Comment(rawValue: name))
            .renderStructured()
    }
    #expect(try render("callEmpty").contains("return virtual EmptyClass.Empty.work(self: arg0, arg1)\n"))
    #expect(try render("callOther").contains("return virtual EmptyClass.Empty.other(self: arg0, arg1)\n"))
    #expect(try render("callStored").contains("return virtual EmptyClass.Stored.work(self: arg0, arg1)\n"))
}

@Test func aRuntimeLaidOutFieldlessClassStillDeclinesIfPresent() async throws {
    let path = "Fixtures/Sample/libEmptyClassDispatch.resilient.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let text = try #require(functions.first { $0.displayName.hasPrefix("EmptyClass.callEmpty(") }).renderStructured()
    #expect(!text.contains("Empty.work"), "\(text)")
}

@Test func aClassParameterNeedsNoFieldMapButTheSameProof() {
    let classes = ClassTypeIndex(classNames: ["Empty"], qualifiedClassNames: ["F.Empty"])
    let index = ClassParameterFieldIndex(fieldMaps: [:], classTypeIndex: classes)
    #expect(index.fieldMap(ofParameterType: "F.Empty") == nil)
    #expect(index.isClassParameter("F.Empty"))
    for other in ["Empty", "G.Empty", "inout F.Empty", "Swift.Optional<F.Empty>", "F.Empty.Type"] {
        #expect(!index.isClassParameter(other), Comment(rawValue: other))
    }
    let value = ClassTypeIndex(classNames: ["Empty"], qualifiedNonClassNames: ["F.Empty"])
    #expect(!ClassParameterFieldIndex(fieldMaps: [:], classTypeIndex: value).isClassParameter("F.Empty"))
    #expect(!ClassParameterFieldIndex(fieldMaps: [:], classTypeIndex: classes, runtimeLaidOut: ["F.Empty"])
        .isClassParameter("F.Empty"))
    let function = DisassembledFunction(symbol: "$s1F", demangledName: "F.call(F.Empty, Swift.Int) -> Swift.Int",
                                        startAddress: 0x1000, instructions: [], source: .address)
    let arguments = Disassembler.classArguments(of: function, scalarArguments: ["x0": 0, "x1": 1], index: index)
    #expect(arguments.keys.sorted() == [0])
    #expect(arguments[0]?.type == "F.Empty")
    #expect(Disassembler.classArgumentFieldMaps(of: function, scalarArguments: ["x0": 0, "x1": 1], index: index).isEmpty)
}
