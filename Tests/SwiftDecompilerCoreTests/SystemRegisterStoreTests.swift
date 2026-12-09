import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A store through a register an `mrs` wrote printed the raw register,
/// which a condition above had bound to another value: the iOS 12
/// `swift_getOrigOfReplaceable50` shim read `if (x8 == 0) { mem64[x8 +
/// 0x330] = x9 }`, a store near address 0. It names the system register
/// (sysregstore.s, found by the sprint #174 agent).
@Test func aStoreThroughAnMrsDestinationNamesTheSystemRegisterIfPresent() async throws {
    let path = "Fixtures/Sample/libSysRegStore.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler().disassemble(path: path) }
    func render(_ name: String) throws -> String {
        try #require(functions.first { $0.displayName == name }, Comment(rawValue: name)).renderStructured()
    }
    for (name, store) in [("_tlsmark", "mem64[TPIDRRO_EL0 + 0x330] = x9"),
                          ("_tlsarg", "mem64[TPIDRRO_EL0 + 0x18] = 0"),
                          ("_tlscall", "mem64[TPIDRRO_EL0 + 0x20] = 0")] {
        let text = try render(name)
        #expect(text.contains(store), "\(name): \(text)")
    }
}

@Test func onlyAnMrsInTheSameBlockNamesARegistersSource() throws {
    let engine = try #require(CapstoneEngine())
    // mrs x8, TPIDRRO_EL0; str xzr, [x8, #0x18]; mov x8, x0;
    // str xzr, [x8, #0x18]; mrs x9, TPIDRRO_EL0; str xzr, [x8, #8]; ret
    let words: [UInt32] = [0xD53BD068, 0xF9000D1F, 0xAA0003E8, 0xF9000D1F, 0xD53BD069, 0xF900051F, 0xD65F03C0]
    let bytes = words.flatMap { word in (0..<4).map { UInt8(truncatingIfNeeded: word >> (8 * $0)) } }
    let decoded = engine.disassemble(Data(bytes), address: 0x1000)
    try #require(decoded.count == words.count)
    let instructions = decoded.map {
        Instruction(address: $0.address, text: $0.text, controlFlow: $0.controlFlow,
                    branchTarget: $0.branchTarget, detail: $0.detail)
    }
    let source = { (index: Int, register: String) in
        Disassembler.systemRegisterLastWriting(register, before: index, in: instructions, blockStarts: [0x1000])
    }
    #expect(source(1, "x8") == "TPIDRRO_EL0")
    #expect(source(1, "w8") == "TPIDRRO_EL0")
    // A later write of x8 hides the mrs; an mrs into x9 says nothing of x8.
    #expect(source(3, "x8") == nil)
    #expect(source(5, "x8") == nil)
    // A block start between them ends the search.
    #expect(Disassembler.systemRegisterLastWriting("x8", before: 1, in: instructions, blockStarts: [0x1000, 0x1004]) == nil)
}
