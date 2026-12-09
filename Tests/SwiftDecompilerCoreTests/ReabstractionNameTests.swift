import Foundation
import Testing
@testable import SwiftDecompilerCore

@Test func aReabstractionThunkNameKeepsBothFunctionTypes() {
    let name = "reabstraction thunk helper from @callee_guaranteed (@unowned Swift.Int) -> (@unowned Swift.Int) to @escaping @callee_guaranteed (@in_guaranteed Swift.Int) -> (@out Swift.Int)"
    for prefix in ["", "partial apply forwarder for ", "merged ",
                   "merged partial apply forwarder for ", "partial apply forwarder for merged "] {
        #expect(DisassembledFunction.isReabstractionThunkName(prefix + name))
        #expect(DisassembledFunction.strippedCallee(prefix + name) == prefix + name)
    }
    let suffix = " with unmangled suffix \".1\""
    #expect(DisassembledFunction.strippedCallee("partial apply forwarder for " + name + suffix)
            == "partial apply forwarder for " + name + suffix)
}

@Test func onlyAThunkNameGetsTheWholeSignature() {
    #expect(DisassembledFunction.strippedCallee("M.f(Swift.Int) -> Swift.Int") == "M.f")
    let closure = "closure #1 (Swift.Int) -> Swift.Int in reabstraction thunk helper from M.f(Swift.Int) -> Swift.Int"
    #expect(!DisassembledFunction.isReabstractionThunkName(closure))
}

@Test func aReabstractionForwarderNamesItsTargetIfPresent() async throws {
    let path = "Fixtures/Sample/libReabstractionName.Onone.dylib"
    try #require(FileManager.default.fileExists(atPath: path), "Build \(path) with Fixtures/Sample/build.sh")
    let functions = try await withStableDependencies {
        try await Disassembler(preset: .default).disassemble(path: path)
    }
    let forwarder = try #require(functions.first {
        $0.displayName.hasPrefix("partial apply forwarder for reabstraction thunk helper from")
            && !$0.displayName.contains("unmangled suffix")
    })
    let target = "reabstraction thunk helper from @callee_guaranteed (@unowned Swift.Int) -> (@unowned Swift.Int) to @escaping @callee_guaranteed (@in_guaranteed Swift.Int) -> (@out Swift.Int)"
    for body in [forwarder.renderStructured(), forwarder.renderPseudo()] {
        #expect(body.contains("    \(target)(?, ?, ?, …)"), "\(body)")
        #expect(!body.contains("    reabstraction thunk helper from @callee_guaranteed (?, ?, ?)"), "\(body)")
    }
}
