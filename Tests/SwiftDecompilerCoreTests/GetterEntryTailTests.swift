import Foundation
import Testing
@testable import SwiftDecompilerCore

/// An instance property getter of another image is laid out by position,
/// and the list showed every argument register that held a value.
/// `countOf(_ xs: [String], _ b: Int, _ c: Int, _ d: Int) { xs.count &+ d }`
/// read `Swift.Array.count.getter(arg0, type metadata for Swift.String,
/// arg2, arg3)` at -Onone, and `parse(_ s: String, _ b: Int, _ c: Int) {
/// Int(s) ?? b }` read `Swift._StringObject.sharedUTF8.getter(?, ?, arg1,
/// arg2)` at -O and -Osize: the caller's own formals, still in the
/// registers they arrived in. getterentrytail.swift states each value.

private let entry = ["x0": 0, "x1": 1, "x2": 2, "x3": 3]

@Test func theRegistersACallerReceivedAndLeftAreCutFromTheEnd() {
    let metadata = AbstractValue.address(0x4008)
    // x1 was written for the call: it and x0 below it stay.
    #expect(Disassembler.withoutEntryValueTail(
        [.argument(0), metadata, .argument(2), .argument(3)], entryRegisters: entry) == [.argument(0), metadata])
    // A String caller: its second formal arrived in x2.
    #expect(Disassembler.withoutEntryValueTail(
        [.unknown, .unknown, .argument(1), .argument(2)], entryRegisters: ["x0": 0, "x2": 1, "x3": 2]) == [])
    // An unknown between two of them does not end the run.
    #expect(Disassembler.withoutEntryValueTail(
        [metadata, .argument(1), .unknown, .argument(3)], entryRegisters: entry) == [metadata])
}

@Test func aRegisterSetForTheCallEndsTheRun() {
    let metadata = AbstractValue.address(0x4008)
    #expect(Disassembler.withoutEntryValueTail([.argument(0), metadata], entryRegisters: entry)
        == [.argument(0), metadata])
    // A formal moved to another register was put there for the call.
    #expect(Disassembler.withoutEntryValueTail([.argument(1), .argument(0)], entryRegisters: entry)
        == [.argument(1), .argument(0)])
    // A caller with no seeded formals has nothing to compare.
    #expect(Disassembler.withoutEntryValueTail([.argument(0), .argument(1)], entryRegisters: [:])
        == [.argument(0), .argument(1)])
}

@Test func onlyAnInstancePropertyGetterIsNamedOne() {
    #expect(Disassembler.isInstancePropertyGetterName("Swift.Array.count.getter : Swift.Int"))
    #expect(Disassembler.isInstancePropertyGetterName(
        "Swift._StringObject.sharedUTF8.getter : Swift.UnsafeBufferPointer<Swift.UInt8>"))
    #expect(!Disassembler.isInstancePropertyGetterName("static Swift.Int.max.getter : Swift.Int"))
    #expect(!Disassembler.isInstancePropertyGetterName("Swift.Array.subscript.getter : (Swift.Int) -> A"))
    #expect(!Disassembler.isInstancePropertyGetterName("Swift.Array.count.setter : Swift.Int"))
    #expect(!Disassembler.isInstancePropertyGetterName("Swift.Array.append(A) -> ()"))
}

@Test func anImportedGetterCallShowsNoLeftoverFormalIfPresent() async throws {
    for level in ["Onone", "O", "Osize"] {
        let path = "Fixtures/Sample/libGetterEntryTail.\(level).dylib"
        guard FileManager.default.fileExists(atPath: path) else {
            #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
            continue
        }
        let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
        func body(_ name: String, flat: Bool) throws -> String {
            let function = try #require(functions.first { $0.demangledName?.hasPrefix("GetterEntryTail.\(name)") == true })
            return flat ? function.renderPseudo() : function.renderStructured()
        }
        for flat in [false, true] {
            // c and d are still in x2 and x3; the getter takes neither.
            let count = try body("countOf(", flat: flat)
            #expect(!count.contains("arg2"), Comment(rawValue: count))
            #expect(!count.contains("getter(arg0, type metadata for Swift.String, arg"), Comment(rawValue: count))
            // b and c are still in x2 and x3 at the slow path's getter.
            let parse = try body("parse(", flat: flat)
            #expect(!parse.contains("sharedUTF8.getter(?, ?, arg1, arg2)"), Comment(rawValue: parse))
            if level == "Onone" {
                // The array and its element's metadata were set for the
                // call and stay; the list says it is not proven whole.
                #expect(
                    count.contains("(Swift.Array.count.getter(arg0, type metadata for Swift.String, …) + arg3)"),
                    Comment(rawValue: count))
                // Nothing left over: the list is whole and unmarked.
                let only = try body("countOnly(", flat: flat)
                #expect(only.contains("return Swift.Array.count.getter(arg0)"), Comment(rawValue: only))
            } else {
                #expect(parse.contains("Swift._StringObject.sharedUTF8.getter(…)"), Comment(rawValue: parse))
            }
        }
    }
}

/// The cut is a getter's: it rests on a getter declaring no formal. The
/// synthesized `Hashable._rawHashValue(seed:)` witness of `Mode` passes
/// its seed on in x0, untouched, to the protocol extension's default,
/// which is laid out by position and is no getter. The layout each call
/// site was given is in the probe's `abi.argument-layout` records.
@Test func onlyAGetterIsLaidOutByTheGetterRuleIfPresent() async throws {
    let path = "Fixtures/Sample/libGetterEntryTail.Onone.dylib"
    guard FileManager.default.fileExists(atPath: path) else {
        #expect(ProcessInfo.processInfo.environment["SWIFTDC_REQUIRE_FIXTURES"] == nil, "missing \(path)")
        return
    }
    let recorder = ProbeRecorder(filter: ProbeFilter(events: [ProbeEvent.argumentLayout.id]))
    _ = try await withStableDependencies {
        try await Probe.recording(recorder) { try await Disassembler(preset: .default).disassemble(path: path) }
    }
    func callee(_ record: ProbeRecord) -> String { record["callee"].map { "\($0)" } ?? "" }
    let layouts = recorder.records.filter { $0.event == .argumentLayout }
    let cut = layouts.filter { $0["strategy"] == .label("getter-entry-tail") }
    // countOf's `Array.count.getter`, and nothing that is not a getter.
    #expect(cut.contains { callee($0).hasPrefix("Swift.Array.count.getter") })
    #expect(
        cut.allSatisfy { Disassembler.isInstancePropertyGetterName(callee($0)) },
        Comment(rawValue: cut.map(callee).joined(separator: "\n")))
    // The witness's call is there, with its seed still in x0.
    let hashed = layouts.filter { callee($0).contains("Swift.Hashable._rawHashValue(seed:") }
    #expect(!hashed.isEmpty)
}
