import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `swift_getAtPartialKeyPath` takes the root's address in x0 and the key
/// path in x1, and returns its `Any` through x8 (stdlib KeyPath.swift,
/// `_getAtPartialKeyPath<Root>(root:keyPath:)`; Root comes from the key
/// path's class). With no signature the call took the registers live past
/// them: `getPartial(q, k, z) { q[keyPath: k] }` read
/// `swift_getAtPartialKeyPath(local_20, arg1, arg1, arg2)` at -O and
/// -Osize (valuesweep.swift).

@Test func thePartialKeyPathReadIsDeclaredWithItsTwoRegisters() {
    #expect(DisassembledFunction.cPrototype(of: "swift_getAtPartialKeyPath")?.parameters.count == 2)
    // The result buffer is an input the call writes through.
    #expect(ValueTracer.CallFacts(callee: "swift_getAtPartialKeyPath", namedABIContract: true)
        .passedRegisters.contains(.x(8)))
    for name in ["swift_getAtPartialKeyPath", "_swift_getAtPartialKeyPath"] {
        #expect(!Disassembler.isKnownDirectReturnCallee(name), "\(name)")
    }
    // The declaration is honoured only for libswiftCore's own export.
    #expect(RuntimeFunctionReference(rawSymbol: "_swift_getAtPartialKeyPath", libraryName: "@rpath/libswiftCore.dylib")
        .permitsNonThrowingABI(named: "swift_getAtPartialKeyPath"))
    #expect(!RuntimeFunctionReference(rawSymbol: "_swift_getAtPartialKeyPath", libraryName: "/usr/lib/libobjc.A.dylib")
        .permitsNonThrowingABI(named: "swift_getAtPartialKeyPath"))
}

@Test func aPartialKeyPathReadTakesTheRootAndTheKeyPathIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libValueSweep.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func call(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("ValueSweep.\(name)") == true })
            let text = flat ? function.renderPseudo() : function.renderStructured()
            let line = try #require(
                text.split(separator: "\n").first { $0.contains("swift_getAtPartialKeyPath(") }, Comment(rawValue: text))
            return line.trimmingCharacters(in: .whitespaces)
        }
        for flat in [false, true] {
            // z is live in x2 (and y in x3): neither is passed.
            for name in ["getPartial(", "getPartialLive("] {
                let line = try call(name, flat: flat)
                #expect(line.hasPrefix("swift_getAtPartialKeyPath(local_"), Comment(rawValue: line))
                #expect(line.hasSuffix(", arg1)"), Comment(rawValue: line))
                #expect(line.filter { $0 == "," }.count == 1, Comment(rawValue: line))
            }
        }
    }
}
