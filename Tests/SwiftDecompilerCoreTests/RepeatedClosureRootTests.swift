import Demangling
import Testing
@testable import SwiftDecompilerCore

/// Sprint C06-b. `Arg[1] = [Same As Argument 0]` drops an operand because
/// an earlier entry already carries the closure. The payload naming that
/// entry was not read, so any payload dropped the operand. The first symbol
/// is `droppedargs.swift`'s `sameTwice` as the compiler emits it; the others
/// change only the payload, or remove the closure it refers to. No compiler
/// emits those: they are held so that a clause this cannot follow is never
/// read as one it can.
private func clause(_ symbol: String) throws -> SpecializationClause {
    let name = try demangleAsNode(symbol).print(using: .default)
    // The signature and whether it is complete: the printed index of each
    // parameter is checked by SpecializedNumberingTests.
    guard case .proven(let layout) = DisassembledFunction.specializationClause(symbol: "_" + symbol, printedName: name) else {
        return DisassembledFunction.specializationClause(symbol: "_" + symbol, printedName: name)
    }
    return .proven(SpecializedLayout(signature: layout.signature, isComplete: layout.isComplete))
}

private let prefix = "$s11DroppedArgs9sameTwiceyS3iXE_S2iXESitF"
private let closure = "04$s11A34Args12useSameTwiceyS2i_SitFS2icfU_Si"

@Test func aRepeatedRootThatNamesAnEarlierClosureIsFollowed() throws {
    #expect(try clause(prefix + closure + "Tf1EC0n_n")
        == .proven(SpecializedLayout(signature: "DroppedArgs.sameTwice(Swift.Int, Swift.Int) -> Swift.Int",
                                     isComplete: true)))
}

@Test(arguments: [
    closure + "Tf1EC1n_n",   // names itself
    closure + "Tf1EC2n_n",   // names a later, ordinary entry
    closure + "Tf1EC5n_n",   // names an entry past the list
    closure + "Tf1C1En_n",   // names a later entry, which is a closure
    "Tf1nC0n_n",             // names an earlier entry that is no closure
    "Tf1gC0n_n",             // names an earlier entry that only changes ownership
])
func aRepeatedRootThatNamesNoEarlierClosureIsNotFollowed(suffix: String) throws {
    let result = try clause(prefix + suffix)
    if case .proven(let layout) = result {
        Issue.record("followed as \(layout.signature)")
    }
}
