import Demangling
import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Sprint C07-d. mergedspec.swift: `scaleA` and `scaleB` specialized for
/// Double differ in one constant and are merged. The merged body's name
/// prints `scaleA<A>(A, Swift.Int)`, which seeded nothing, so its calls
/// read `Double.scaled()`. Its registers are the first original's, a
/// Double in d0 and an Int in x0, and then the appended constant in x1.
private func mergedSpecialization(in image: String) async throws -> [String]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else { return nil }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let function = try #require(functions.first {
        $0.displayName.hasPrefix("merged generic specialization <Swift.Double> of MergedSpec.scaleA<")
    })
    return [function.renderStructured(), function.renderPseudo()]
}

@Test func aMergedSpecializationReadsItsFirstOriginalsFormalsIfPresent() async throws {
    guard let views = try await mergedSpecialization(in: "libMergedSpec.opt.dylib") else { return }
    for text in views {
        // s(s(K) ^ n), s(n &* 3), s(n &+ 7), s(n &- 11): n is arg1, K arg2.
        #expect(text.contains("Swift.Double.scaled(self: ?, ((extension in MergedSpec):Swift.Double.scaled(self: ?, arg2) ^ arg1))"),
                Comment(rawValue: text))
        #expect(text.contains("Swift.Double.scaled(self: ?, (arg1 + (arg1 << 1)))"), Comment(rawValue: text))
        #expect(text.contains("Swift.Double.scaled(self: ?, (arg1 + 7))"), Comment(rawValue: text))
        #expect(text.contains("Swift.Double.scaled(self: ?, (arg1 - 11))"), Comment(rawValue: text))
        #expect(!text.contains("scaled(?)") && !text.contains("scaled()"), Comment(rawValue: text))
    }
}

/// At -Osize the later calls go through an outlined fragment; the first
/// still takes the appended constant.
@Test func aMergedSpecializationReadsItsConstantAtOsizeIfPresent() async throws {
    guard let views = try await mergedSpecialization(in: "libMergedSpec.size.dylib") else { return }
    for text in views {
        #expect(text.contains("(extension in MergedSpec):Swift.Double.scaled(self: ?, arg2)\n"), Comment(rawValue: text))
    }
}

private func mergedSignature(_ symbol: String, printedName: String? = nil) throws -> String? {
    let name = try printedName ?? demangleAsNode(symbol).print(using: .default)
    return DisassembledFunction.mergedSpecializationSignature(symbol: "_" + symbol, printedName: name)
}

/// Only a merge over one generic specialization that drops and reorders
/// nothing has a proven list.
@Test func onlyAMergeOverOneWholeGenericSpecializationHasASignature() throws {
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5Tm")
        == "MergedSpec.scaleA(Swift.Double, Swift.Int) -> Swift.Int")
    // Not merged: the specialization clause is the one that answers.
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5") == nil)
    // A merged function that is no specialization.
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFTm") == nil)
    #expect(try mergedSignature("$s10Conditions2gayyFTm") == nil)
    // A merge over a function signature specialization.
    #expect(try mergedSignature("$s7EnumFam3BoxCyACSicfCTf4nd_nTm") == nil)
    // Over a generic specialization and a signature one.
    #expect(try mergedSignature("$s9CallArity3genyS2i_xtlFSi_Tg5Tf4nd_nTm") == nil)
    // The specialization dropped a metatype: its list renumbers.
    #expect(try mergedSignature("$s11DroppedArgs5floatySdxm_SdSitlFs4Int8V_Ttg5Tm") == nil)
    // A symbol whose name is another's.
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5Tm",
                                printedName: "merged MergedSpec.other(Swift.Int) -> Swift.Int") == nil)
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5Tm",
                                printedName: "MergedSpec.other(Swift.Int) -> Swift.Int") == nil)
    // Another wrapper over a generic specialization.
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5TA") == nil)
    // Two clauses and no merge: three parts whose first is no `merged`.
    #expect(try mergedSignature("$s9CallArity3genyS2i_xtlFSi_Tg5Tf4nd_n") == nil)
    // A local function takes what it captured after its formals. In the
    // toolchain's libSwiftIfConfig this one's body reads x3 to x7 too.
    #expect(try mergedSignature("$s21CompilerSwiftIfConfig20ActiveSyntaxRewriterC28applyBaseToPostfixExpression33_88463D64EC7119CBAB0E1544D9A4ACD5LL4base7postfix0abF004ExprF0VAJ_AJtF8tryApplyL_yAJSgs15WritableKeyPathCyxAJGAH0vF8ProtocolRzlFAH021GenericSpecializationvF0V_Tg5Tm") == nil)
    // A merge over a signature specialization that drops nothing.
    #expect(try mergedSignature("$s10MergedSpec4sinkySiSd_SitFTf4gn_nTm") == nil)
    // A symbol first asked about under another's name.
    #expect(try mergedSignature("$s15Specializations4bumpyxxSjRzlFSd_Tg5Tm",
                                printedName: "merged MergedSpec.other(Swift.Int) -> Swift.Int") == nil)
    // And the same answers a second time, from the memo.
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5Tm")
        == "MergedSpec.scaleA(Swift.Double, Swift.Int) -> Swift.Int")
    #expect(try mergedSignature("$s10MergedSpec6scaleAySix_SitAA8ScalableRzlFSd_Tg5Tm",
                                printedName: "merged MergedSpec.other(Swift.Int) -> Swift.Int") == nil)
}
