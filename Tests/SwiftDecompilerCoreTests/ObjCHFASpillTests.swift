import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint #133 (L10-b): an HFA that does not fit the v registers left goes
/// whole to the stack and no later floating argument takes a v register,
/// while the GP bank goes on. objchfaspill.m's sends are the oracle: selfH7
/// puts H at [sp], d at [sp, #16] and n in x2, and never writes d7; selfM7's
/// `{double; long}` is no HFA (d in d7); selfF6's H fits in d6/d7.
@Test(arguments: ["O1", "O2"])
func anHFAThatDoesNotFitSpillsWholeIfPresent(level: String) async throws {
    let path = "Fixtures/Sample/libObjCHFASpill.\(level).dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies {
        try await Disassembler().disassemble(path: path, functionFilter: "HFASpill self")
    }
    for (name, send) in [
        ("-[HFASpill selfH7]", "[self a0:1.5 a1:2.5 a2:3.5 a3:4.5 a4:5.5 a5:6.5 a6:7.5 h:? n:10 d:11.5]"),
        ("-[HFASpill selfM7]", "[self a0:1.5 a1:2.5 a2:3.5 a3:4.5 a4:5.5 a5:6.5 a6:7.5 m:? n:10 d:11.5]"),
        ("-[HFASpill selfF6]", "[self a0:1.5 a1:2.5 a2:3.5 a3:4.5 a4:5.5 a5:6.5 h:? n:10 d:11.5]"),
    ] {
        let function = try #require(functions.first { $0.displayName == name }, "\(level) \(name)")
        for text in [function.renderStructured(), function.renderPseudo()] {
            #expect(text.contains(send), "\(level) \(name):\n\(text)")
        }
    }
}
