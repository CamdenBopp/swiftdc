import Foundation
import Testing
@testable import SwiftDecompilerCore

/// `a.speak(n)` on a `Base` goes through the vtable. `Base.speak`
/// ignores `self`, and its body was taken as proof that the call has no
/// receiver: `Base.speak(arg0)`. `Sub.speak` reads a field of the object
/// in x20 (slotreceiver.swift). The whole image is rendered, because a
/// filtered run has no summary of the callee and always showed it.
@Test func aVTableCallKeepsItsReceiverIfPresent() async throws {
    let path = "Fixtures/Sample/libSlotReceiver.opt.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    func text(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName.hasPrefix("SlotReceiver.\(name)(") }, "\(name)").renderStructured()
    }
    let use = try text("useSpeak")
    #expect(use.contains("return (virtual SlotReceiver.Base.speak(self: arg1, arg0) + 100)"), Comment(rawValue: use))
    let tail = try text("tailSpeak")
    #expect(tail.contains("return virtual SlotReceiver.Base.speak(self: arg1, arg0)"), Comment(rawValue: tail))
    // A direct call to a clone that dropped `self` takes none.
    let mute = try text("useMute")
    #expect(mute.contains("SlotReceiver.Mute.ping(arg0) + 1)") && !mute.contains("self:"), Comment(rawValue: mute))
}
