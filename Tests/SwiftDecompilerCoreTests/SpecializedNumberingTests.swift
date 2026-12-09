import Foundation
import Testing
import Demangling
@testable import SwiftDecompilerCore

/// A specialization is printed under the unspecialized declaration's
/// name, and its registers follow a shorter list. `float<Int8>(A.Type,
/// Swift.Double, Swift.Int)` in droppedargs.swift takes no metatype: its
/// body is `fadd d0, d0, d0; scvtf d1, x0; fadd d0, d0, d1`, rendered
/// `((arg0 + arg0) + Double(arg1)) + 1.0`. Read against the header, that
/// doubled a metatype and converted a Double. A line under the header now
/// states the list the numbers follow.
private let line = "// arguments are numbered as it takes them: "

@Test func aLayoutRenumbersOnlyWhereAnIndexMoves() {
    func layout(_ indices: [Int?]) -> SpecializedLayout {
        SpecializedLayout(signature: "M.f(Swift.Int) -> Swift.Int", isComplete: true, printedIndices: indices)
    }
    #expect(!layout([]).renumbers)
    #expect(!layout([0, 1]).renumbers)       // a trailing formal dropped
    #expect(layout([1, 2]).renumbers)        // the first formal dropped
    #expect(layout([0, 2]).renumbers)        // one in the middle dropped
    #expect(layout([0, nil]).renumbers)      // a capture after the formals
}

/// The printed index of each parameter a clause leaves, from the symbol
/// alone: a leading metatype dropped, a trailing one dropped, and a
/// propagated closure whose capture has no printed index.
@Test func aClauseRecordsWhereEachSurvivorWasPrinted() throws {
    func indices(_ symbol: String) throws -> [Int?]? {
        let name = try demangleAsNode(symbol).print(using: .default)
        guard case .proven(let layout) = DisassembledFunction.specializationClause(symbol: "_" + symbol, printedName: name)
        else { return nil }
        return layout.printedIndices
    }
    #expect(try indices("$s11DroppedArgs5floatySdxm_SdSitlFs4Int8V_Ttg5") == [1, 2])
    #expect(try indices("$s11DroppedArgs4lastyS2i_SixmtlFs5Int16V_Tt1g5") == [0, 1])
    #expect(try indices("$s11DroppedArgs5applyySixm_S3iXEtlFSi_Ttg504$s11A26Args8useApplyyS2iFS2iXEfU_SiTf1nc_n") == [1, nil])
}

@Test func aSpecializationThatRenumbersSaysWhatItTakesIfPresent() async throws {
    let path = "Fixtures/Sample/libDroppedArgs.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func function(_ prefix: String) throws -> DisassembledFunction {
        try #require(functions.first { $0.displayName.hasPrefix(prefix) }, "\(prefix)")
    }
    let float = try function("generic specialization <Swift.Int8> of DroppedArgs.float<A>(")
    let expected = line + "DroppedArgs.float(Swift.Double, Swift.Int) -> Swift.Double"
    for (view, text) in [("structured", float.renderStructured()), ("pseudo", float.renderPseudo()), ("listing", float.render())] {
        let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
        #expect(lines.contains(expected), "\(view): \(text)")
    }
    // A function of one block is structured as its flat view. One with
    // branches goes through the structurer, which prints the line itself.
    let branching = try #require(functions.first { $0.specializedLayoutLine() != nil && $0.basicBlocks().count > 1 })
    #expect(branching.renderStructured().contains(line), "\(branching.displayName)")
    // The metatype is last: every surviving parameter keeps its number.
    let last = try function("generic specialization <Swift.Int16> of DroppedArgs.last<A>(")
    #expect(!last.renderStructured().contains(line) && !last.render().contains(line))
    // The unspecialized function takes what its name lists.
    let plain = try function("DroppedArgs.float<A>(")
    #expect(!plain.renderStructured().contains(line))
    // A closure-propagated clone takes the closure's capture where the
    // printed list has the closure.
    let propagated = try #require(functions.first {
        $0.displayName.contains("Closure Propagated") && $0.displayName.contains("DroppedArgs.apply<A>(")
    })
    #expect(propagated.renderStructured().contains(line + "DroppedArgs.apply("), "\(propagated.renderStructured())")
}

/// The line claims only what the clause proves. A capture's type is `?`:
/// the clause prints a capture by address like one by value, and -O `run1`
/// specialized for `capVar` takes the address of a `var` in x0 (`ldr x8,
/// [x0]`, `str x9, [x0]`), not the Int the line said. A list cut at a
/// capture the clause cannot place ends in `…`: `takeFn` specialized for
/// `caps` also takes a Double in d0, and the line read as two Ints and
/// nothing more (specheader.swift).
@Test func aSpecializationHeaderClaimsOnlyWhatTheClauseProvesIfPresent() async throws {
    let path = "Fixtures/Sample/libSpecHeader.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let lines = functions.compactMap { $0.specializedLayoutLine() }
    #expect(lines.contains(line + "SpecHeader.takeFn(?, ?, …) -> Swift.Int"), "\(lines)")
    #expect(lines.contains(line + "SpecHeader.run1(?) -> Swift.Int"), "\(lines)")
    #expect(!lines.contains { $0.contains("Swift.Int,") || $0.contains("(Swift.Int)") }, "\(lines)")
}
