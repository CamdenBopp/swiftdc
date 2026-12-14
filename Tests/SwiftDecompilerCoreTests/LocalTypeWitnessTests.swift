import Foundation
import Testing
@testable import SwiftDecompilerCore

/// Code the compiler makes for a type (a value witness, a metadata
/// accessor, an outlined copy) has no function type of its own. For a
/// type declared inside a function its name prints that function's
/// signature, which is not the witness's.

/// One symbol of each kind, from the fixtures. None declares a call
/// signature, and each is read (not nil), so the printed text is never
/// consulted for it.
@Test func codeMadeForATypeDeclaresNoSignature() {
    let symbols = [
        "valueWitness": "$s10ArrayCount6ACWrapVwet",
        "typeMetadataAccessFunction": "$s10AccessTwin5MeterCMa",
        "typeMetadataCompletionFunction": "$s10ClassParam3BoxCMr",
        "typeMetadataInstantiationFunction": "$s10ClassParam3BoxCMi",
        "lazyProtocolWitnessTableAccessor": "$s10CoroFinish4FailVACs5ErrorAAWl",
        "baseWitnessTableAccessor": "$s10ParkedSelf4ModeOSHAASQWb",
        "associatedTypeWitnessTableAccessor": "$s12AsyncWitness9CountdownVScIAA7FailureScI_s5ErrorPWT",
        "methodLookupFunction": "$s10EmptyClass0A0CMu",
        "globalVariableOnceFunction": "$s10TailRetain6shared_WZ",
        "outlinedCopy": "$s10Foundation4DataV15_RepresentationOWOy",
        "outlinedConsume": "$s10Foundation4DataV15_RepresentationOWOe",
        "outlinedDestroy": "$s10ClassParam4NodeCSgWOh",
        "outlinedInitializeWithTake": "$s12OutlinedCopy1P_pWOb",
        "outlinedInitializeWithCopy": "$s11CondWitness4WrapVyxGlWOc",
    ]
    for (kind, symbol) in symbols.sorted(by: { $0.key < $1.key }) {
        let signature = SwiftEntitySignature.of(mangled: symbol)
        #expect(signature != nil, "\(kind)")
        #expect(signature?.declaresCallSignature == false, "\(kind)")
        #expect(signature?.formals == nil && signature?.result == nil, "\(kind)")
    }
    // The witnesses of a type local to `badgeHash(_: Int, local: Bool) -> AnyHashable`.
    let local = SwiftEntitySignature.of(mangled: "_$s14PrivateWitness9badgeHash_5locals11AnyHashableVSi_SbtF5BadgeL_Vwet")
    #expect(local != nil && local?.declaresCallSignature == false)
    // Data named after a function is still not read.
    #expect(SwiftEntitySignature.of(mangled: "$s10StructArgs7callVaryS2iFTv_r") == nil)
}

private func structured(_ image: String) async throws -> [String: [String]]? {
    let path = "Fixtures/Sample/\(image)"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(image)")
        return nil
    }
    return try await withStableDependencies {
        let functions = try await Disassembler(preset: .default).disassemble(path: path)
        return Dictionary(functions.map { ($0.displayName, $0.renderStructured().components(separatedBy: "\n")) },
                          uniquingKeysWith: { a, _ in a })
    }
}

/// `cbz w1, …; cmp w1, #0xff; b.lo …`: arg1 is the witness's empty-case
/// count, a 32-bit value, not the enclosing function's `local: Bool`.
@Test func aLocalTypesWitnessIsNotGivenItsFunctionsFormalsIfPresent() async throws {
    guard let bodies = try await structured("libPrivateWitness.dylib") else { return }
    let name = "getEnumTagSinglePayload value witness for Badge #1 in PrivateWitness.badgeHash(_: Swift.Int, local: Swift.Bool) -> Swift.AnyHashable"
    let body = try #require(bodies[name], "\(bodies.keys.sorted().prefix(40))")
    #expect(body.contains("    if ((arg1 & 0xffffffff) == 0) {"), "\(body)")
    #expect(body.contains("        if ((arg1 & 0xffffffff) <ᵁ 255) {"), "\(body)")
    #expect(!body.contains { $0.contains("(arg1 == 0)") || $0.contains("(arg1 <ᵁ 255)") }, "\(body)")
    #expect(DisassembledFunction.splitSignature(name) == nil)
}

/// `make()` takes nothing, and its local type's witnesses take the
/// destination and the source: read as `make`, they showed raw `x0`.
@Test func aLocalTypesWitnessKeepsItsOwnArgumentsIfPresent() async throws {
    guard let bodies = try await structured("libLocalTypes.dylib") else { return }
    let name = "assignWithCopy value witness for Local #1 in LocalTypes.Outer.make() -> Any"
    let body = try #require(bodies[name], "\(bodies.keys.sorted().prefix(40))")
    #expect(body.contains { $0.hasPrefix("    mem64[arg0] = ") }, "\(body)")
    #expect(!body.contains { $0.contains("mem64[x0") }, "\(body)")
    #expect(DisassembledFunction.splitSignature(name) == nil)
    // A member of the local type still has its own signature.
    #expect(DisassembledFunction.splitSignature(
        "bump() -> Swift.Int in LocalCounter #1 in LocalTypes.Outer.makeCounter() -> Swift.AnyObject")?.result == "Swift.Int")
}
