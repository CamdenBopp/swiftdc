import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A call to a function whose tuple result takes buffers ahead of its
/// formals was laid out from x0. `anyInt(k &+ 10, 11)` read
/// `anyInt(local_40, (arg0 + 10))`, the buffer as k and k as j with j
/// dropped; `v.anyInt(k &+ 24, 25)` read `Duo.anyInt(self: (25, arg0.a),
/// local_40, (arg1 + 24))`; `c.pair(b, a)` read `Keep.pair(self: arg0,
/// local_48, arg2)` at -Onone. leadingbuffers.swift states each call.

@Test func aCallThatMayPassResultBuffersPlacesNoArgumentIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libLeadingBuffers.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("LeadingBuffers.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        /// The one line of `body` that calls `callee`.
        func call(_ callee: String, in body: String) throws -> String {
            let line = try #require(body.split(separator: "\n").first { $0.contains(callee + "(") },
                                    Comment(rawValue: body))
            return String(line)
        }
        for flat in [false, true] {
            // The frame buffer in x0 is no formal, and k + 10 is not j.
            let free = try body("callFree(", flat: flat)
            #expect(free.contains("LeadingBuffers.anyInt(…)"), Comment(rawValue: free))
            // The receiver in x20 stays.
            let keep = try body("callKeep(", flat: flat)
            #expect(keep.contains("LeadingBuffers.Keep.pair(self: arg0, …)"), Comment(rawValue: keep))
            // A value self follows the formals: (25, v.a) was never it.
            let duo = try call("Duo.anyInt", in: body("callDuo(", flat: flat))
            #expect(duo.hasSuffix("…)"), Comment(rawValue: duo))
            #expect(!duo.contains("local_") && !duo.contains("25") && !duo.contains("arg1 + 24"),
                    Comment(rawValue: duo))
            // Two buffers and then k + 40.
            let hold = try call("Hold.both", in: body("callHold<", flat: flat))
            #expect(hold.hasSuffix("…)") && !hold.contains("buffer0"), Comment(rawValue: hold))
            // A function of no formals takes none: its list stays closed.
            let none = try body("callNone(", flat: flat)
            #expect(none.contains("LeadingBuffers.anyNone()"), Comment(rawValue: none))
            // So does a getter's, and its self is not the buffer.
            let pair = try call("Duo.anyPair.getter", in: body("callPair(", flat: flat))
            #expect(!pair.contains("…") && !pair.contains("local_") && !pair.contains("arg0.a"),
                    Comment(rawValue: pair))
            // Loadable elements take no buffer: both formals are placed.
            let plain = try body("callPlain(", flat: flat)
            #expect(plain.contains("LeadingBuffers.plain((arg0 + 12), 13)"), Comment(rawValue: plain))
            let pt = try body("callPt(", flat: flat)
            #expect(pt.contains("LeadingBuffers.ptInt((arg0 + 14), 15)"), Comment(rawValue: pt))
        }
    }
}
