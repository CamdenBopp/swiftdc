import Foundation
import Testing
@testable import SwiftDecompilerCore

/// A callee whose signature lists no formal was laid out by position, so
/// it took whatever the caller's registers held. noformals.swift's `push`
/// calls `Array<Int>._makeUniqueAndReserveCapacityIfNotUnique()` with its
/// own two parameters still in x0 and x1, and the call read `(self: arg0,
/// arg0, arg1)`.

@Test func aSignatureWithAnEmptyListListsNoFormals() {
    #expect(Disassembler.listsNoFormals("generic specialization <Swift.Int> of Swift.Array._makeUniqueAndReserveCapacityIfNotUnique() -> ()"))
    #expect(Disassembler.listsNoFormals("M.f() -> Swift.Int"))
    #expect(!Disassembler.listsNoFormals("M.f(Swift.Int) -> Swift.Int"))
    #expect(!Disassembler.listsNoFormals("M.f(_: Swift.Int, _: Swift.Int) -> ()"))
    // No signature at all proves nothing.
    #expect(!Disassembler.listsNoFormals("sub_1000"))
}

/// The body is asked as well as the name: any read of an argument
/// register, of the incoming stack, or a transfer that could hand the
/// caller's registers on, and the callee is not shown to take nothing.
@Test func aBodyThatReadsAnyArgumentIsNotArgumentless() {
    func reads(general: Int = 0, floating: Int = 0, may: UInt8 = 0, stack: Bool = false, opaque: Bool = false) -> Bool {
        !Disassembler.readsNoArgument(general: general, floating: floating, mayReadFloating: may,
                                      stack: stack, opaqueTransfer: opaque)
    }
    #expect(!reads())
    #expect(reads(general: 1))
    #expect(reads(floating: 1))
    #expect(reads(may: 0b10))
    #expect(reads(stack: true))
    #expect(reads(opaque: true))
}

@Test func aCalleeWithNoFormalsTakesNoneOfItsCallersRegistersIfPresent() async throws {
    let path = "Fixtures/Sample/libNoFormals.size.dylib"
    guard FileManager.default.fileExists(atPath: path) else { return }
    let functions = try await withStableDependencies { try await Disassembler(preset: .default).disassemble(path: path) }
    let push = try #require(functions.first { $0.displayName.hasPrefix("NoFormals.push(") })
    let call = try #require(push.instructions.first {
        DisassembledFunction.calleeName(of: $0)?.contains("_makeUniqueAndReserveCapacityIfNotUnique") == true
    })
    #expect(call.callArguments == nil || call.callArguments == [], "\(String(describing: call.callArguments))")
    #expect(call.callSelf == "arg0")
    let line = try #require(push.renderStructured().components(separatedBy: "\n").first {
        $0.contains("_makeUniqueAndReserveCapacityIfNotUnique")
    })
    #expect(line.hasSuffix("_makeUniqueAndReserveCapacityIfNotUnique(self: arg0)"), "\(line)")
}
