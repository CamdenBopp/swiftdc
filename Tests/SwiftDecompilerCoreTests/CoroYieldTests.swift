import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A `yielding borrow` / `yielding mutate` ramp yields at every `ret`; it
/// finishes only in its `.resume.N` continuation. Their names demangle as
/// `….yielding_borrow` / `….yielding_mutate`, which the ramp test did not
/// match, so each `ret` read as the accessor's end: `return` at -Onone
/// after the branch on `flag`, and `if (x23 == 0) { return } else {
/// return }` for every ramp under `-enable-arm64-corocc` (coroyield.swift;
/// found by the sprint #201 agent).
@Test(arguments: ["libCoroYield.Onone.dylib", "libCoroYield.cc.O.dylib"])
func aYieldingAccessorRampYieldsAtEachReturnIfPresent(image: String) async throws {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    let ramps = functions.filter {
        ($0.displayName.contains(".yielding_mutate") || $0.displayName.contains(".yielding_borrow"))
            && !$0.displayName.contains(".resume")
    }
    #expect(ramps.contains { $0.displayName.hasPrefix("CoroYield.C.pick.yielding_mutate") })
    #expect(ramps.contains { $0.displayName.hasPrefix("CoroYield.C.pick.yielding_borrow") })
    for ramp in ramps {
        let text = ramp.renderStructured()
        #expect(!text.contains("return"), "\(ramp.displayName)\n\(text)")
    }
    let pick = try #require(ramps.first { $0.displayName.hasPrefix("CoroYield.C.pick.yielding_mutate") })
    #expect(pick.renderStructured().contains("yield ?"), "\(pick.renderStructured())")
}
