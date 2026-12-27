import Foundation
import Testing
@testable import SwiftDecompilerCore

/// tailwhole.swift: a function whose result is one proven register
/// returns what its tail callee leaves there when the callee declares
/// the same kind of value under another type name.
@Test func aResultReturnsThroughACalleeOfTheSameKindIfPresent() async throws {
    let path = "Fixtures/Sample/libTailWhole.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let expected = [
        // An Int64 from an Int callee.
        "TailWhole.widen(Swift.Int) -> Swift.Int64": ["return TailWhole.scale(arg0, 3)"],
        // A C symbol declares nothing: the call, then an exit whose value
        // is not claimed.
        "TailWhole.viaC(Swift.Int) -> Swift.Int": ["ext_value(…)", "return ?"],
        // A UInt from an Int callee: reinterpreted, so the value is declined.
        "TailWhole.asUnsigned(Swift.Int) -> Swift.UInt": ["TailWhole.scale(arg0, 5)", "return ?"],
        // A Bool is one bit of the register.
        "TailWhole.flag(Swift.Int) -> Swift.Bool": ["ext_flag(…)", "return ?"],
        "TailWhole.relay(Swift.Int) -> ()": ["ext_note(…)"],
    ]
    for (name, statement) in expected.sorted(by: { $0.key < $1.key }) {
        let function = try #require(functions.first { $0.demangledName == name }, "\(name)")
        for text in [function.renderPseudo(), function.renderStructured()] {
            let body = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.hasPrefix("//") && !$0.hasSuffix("{") && !$0.hasSuffix(":") && $0 != "}" }
            #expect(body == statement, "\(name): \(text)")
        }
    }
}

/// requiredinit: `Base.init(Int) -> Base` is a branch to the identical
/// `Sub.init`, a reference under another class's name.
@Test func aClassResultReturnsThroughAnotherClasssInitializerIfPresent() async throws {
    let path = "Fixtures/Sample/libRequiredInit.size.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first { $0.demangledName == "RequiredInit.Base.init(Swift.Int) -> RequiredInit.Base" })
    #expect(function.renderStructured().contains("    return RequiredInit.Sub.init(self: self, arg0)\n"))
    #expect(function.renderPseudo().contains("return RequiredInit.Sub.init(self: self, arg0)"))
}

@Test func aTailOfAnotherTypeNeedsACalleeOfTheSameKind() {
    let classes = ClassTypeIndex(qualifiedClassNames: ["Example.Base", "Example.Sub"])
    func sites(caller: String = "Example.tail(Swift.Int) -> Swift.Int64", callee: String) -> Set<UInt64> {
        let instruction = Instruction(address: 0x1000, text: "b", annotation: "→ \(callee)",
                                      controlFlow: .branch, branchTarget: 0x2000)
        let function = DisassembledFunction(symbol: "_tail", demangledName: caller, startAddress: 0x1000,
                                            instructions: [instruction], source: .symbol)
        return Disassembler.scalarTailReturnSites(in: function, classTypeIndex: classes)
    }
    let made = "Example.make(Swift.Int) -> Example.Base"
    // Another name for the same kind of value.
    #expect(sites(callee: "Example.leaf(Swift.Int) -> Swift.Int") == [0x1000])
    #expect(sites(caller: made, callee: "Example.other(Swift.Int) -> Example.Sub") == [0x1000])
    // Another kind of value.
    #expect(sites(callee: "Example.leaf(Swift.Int) -> Swift.UInt").isEmpty)
    #expect(sites(callee: "Example.leaf(Swift.Int) -> Swift.Double").isEmpty)
    #expect(sites(caller: made, callee: "Example.leaf(Swift.Int) -> Swift.Int").isEmpty)
    #expect(sites(caller: made, callee: "Example.leaf(Swift.Int) -> Swift.Optional<Example.Sub>").isEmpty)
    // Nothing, or never: no kind of value, though neither has a class.
    #expect(sites(caller: made, callee: "Example.leaf(Swift.Int) -> ()").isEmpty)
    #expect(sites(caller: made, callee: "Example.leaf(Swift.Int) -> Swift.Never").isEmpty)
    #expect(sites(caller: made, callee: "Example.leaf(Swift.Int) -> Never").isEmpty)
    // A name that declares nothing.
    #expect(sites(callee: "ext_value").isEmpty)
    #expect(sites(callee: "OUTLINED_FUNCTION_3").isEmpty)
    // Still not an async or throwing callee, or a head that is no plain name.
    #expect(sites(callee: "Example.leaf(Swift.Int) async -> Swift.Int").isEmpty)
    #expect(sites(callee: "Example.leaf(Swift.Int) throws -> Swift.Int").isEmpty)
    #expect(sites(callee: "generic specialization <Swift.Int> of Example.leaf(Swift.Int) -> Swift.Int").isEmpty)
    // A narrow result forwards only its own width and sign; a float only a float of its width.
    #expect(sites(caller: "Example.tail(Swift.Int) -> Swift.Int8", callee: "Example.leaf(Swift.Int) -> Swift.Int8") == [0x1000])
    #expect(sites(caller: "Example.tail(Swift.Int) -> Swift.Int16", callee: "Example.leaf(Swift.Int) -> Swift.Int8").isEmpty)
    #expect(sites(caller: "Example.tail(Swift.Int) -> Swift.Double", callee: "Example.leaf(Swift.Int) -> Swift.Float80").isEmpty)
}
