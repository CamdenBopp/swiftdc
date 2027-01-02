import Foundation
import Testing
@testable import SwiftDecompilerCore

/// The mutable addressor of a type's member variable of another image is
/// a static stored property's, which takes nothing, or an instance
/// property's own, which takes `self`: both are mangled the same way, and
/// there is no body to read. Laid out by position, `free3(a, b, c) {
/// Cfg.level = a; return Cfg.lazyLevel &+ b &+ c }` read
/// `Cfg.level.unsafeMutableAddressor(arg0, arg1, arg2)` at -Onone and
/// `(self: arg1, arg0, arg1, arg2)` at -O and -Osize, where b is parked in
/// x20 across the call. memberaddressor.swift states each value.

@Test func aMemberVariablesMutableAddressorIsNamedOne() {
    #expect(DisassembledFunction.isMemberVariableAddressor("lib.Cfg.level.unsafeMutableAddressor : Swift.Int"))
    #expect(DisassembledFunction.isMemberVariableAddressor(
        "lib.Outer.Cfg.table.unsafeMutableAddressor : Swift.Array<Swift.Int>"))
    #expect(DisassembledFunction.isMemberVariableAddressor(
        "(extension in lib):Swift.Int.cached.unsafeMutableAddressor : Swift.Int"))
}

@Test func aGlobalsAddressorAndASubscriptsAreNotAMemberVariables() {
    // A global's takes nothing, by its name: `isGlobalVariableAddressor`.
    #expect(!DisassembledFunction.isMemberVariableAddressor("lib.shared.unsafeMutableAddressor : Swift.Int"))
    #expect(DisassembledFunction.isGlobalVariableAddressor("lib.shared.unsafeMutableAddressor : Swift.Int"))
    // A subscript's takes its indices.
    #expect(!DisassembledFunction.isMemberVariableAddressor(
        "Swift.Array.subscript.unsafeMutableAddressor : (Swift.Int) -> A"))
    #expect(!DisassembledFunction.isMemberVariableAddressor("lib.Cfg.level.getter : Swift.Int"))
    #expect(!DisassembledFunction.isMemberVariableAddressor("lib.Cfg.level.unsafeAddressor : Swift.Int"))
    #expect(!DisassembledFunction.isMemberVariableAddressor("lib.Cfg.bump(Swift.Int) -> Swift.Int"))
}

@Test func anImportedMemberAddressorCallClaimsNoArgumentAndNoSelfIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libMemberAddressor.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("MemberAddressor.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            let free = try body("free3(", flat: flat)
            // a, b and c are free3's own, still in x0 to x2 at the call.
            #expect(free.contains("let r0 = lib.Cfg.level.unsafeMutableAddressor(…)"), Comment(rawValue: free))
            // x0 at the second call is the first addressor's result (or,
            // at -Onone, a reloaded for the store).
            #expect(free.contains("lib.Cfg.lazyLevel.unsafeMutableAddressor(…)"), Comment(rawValue: free))
            // x20 holds b across the call at -O and -Osize: no receiver.
            #expect(!free.contains("self:"), Comment(rawValue: free))
            // The store through the result is still a's.
            #expect(free.contains("mem64[r0] = arg0"), Comment(rawValue: free))
            // A global's addressor takes nothing, as before.
            let global = try body("global3(", flat: flat)
            #expect(global.contains("let r0 = lib.shared.unsafeMutableAddressor()"), Comment(rawValue: global))
            if level == "Onone" {
                // An addressor of this image has a body, which settles
                // what the name cannot: a static stored property's takes
                // nothing, and an instance property's own takes the
                // `self` its caller put in x20 (`mov x20, x1`).
                let local = try body("local3(", flat: flat)
                #expect(
                    local.contains("let r0 = MemberAddressor.Local.level.unsafeMutableAddressor()"),
                    Comment(rawValue: local))
                let boxed = try body("boxed3(", flat: flat)
                #expect(
                    boxed.contains("let r0 = MemberAddressor.Box.value.unsafeMutableAddressor(self: arg1)"),
                    Comment(rawValue: boxed))
            }
        }
    }
}
